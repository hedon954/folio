import AppKit
import Foundation

@MainActor
protocol WorkspaceFileGuard: AnyObject {
    func prepareFileOperation(affecting url: URL) async -> Bool
    func noteMoved(from: URL, to: URL)
    func noteDeleted(_ url: URL)
}

@MainActor
final class WorkspaceStore: ObservableObject {
    @Published private(set) var roots: [FolderNode] = []
    @Published private(set) var rootURLs: [URL] = []
    @Published private(set) var scanning = false
    @Published private var canvasesByFolder: [String: [CanvasFile]] = [:]
    @Published var expandedFolders: Set<String> = [] {
        didSet { persistExpandedFolders() }
    }

    @Published private(set) var pendingReveal: URL?

    @Published var selectedFolder: URL? {
        didSet {
            if let selectedFolder {
                let canonical = URL(fileURLWithPath: FolderReveal.canonical(selectedFolder).path, isDirectory: true)
                if canonical != selectedFolder {
                    self.selectedFolder = canonical
                    return
                }
                revealFolderAncestors(canonical)
            }
            persistSelection()
        }
    }

    weak var fileGuard: WorkspaceFileGuard?
    var emptyCanvasData: () throws -> Data
    var onRefreshed: () -> Void = {}
    private let defaults: UserDefaults
    private let rootsKey = "workspaceRoots"
    private let folderKey = "selectedFolder"
    private let expandedFoldersKey = "expandedFolders"
    private let fileKey = "lastMainFile"
    private var suppressSelectionPersist = false

    init(defaults: UserDefaults = AppLocations.preferences, emptyCanvasData: @escaping () throws -> Data = { Data("{}".utf8) }) {
        self.defaults = defaults
        self.emptyCanvasData = emptyCanvasData
        let stored = defaults.stringArray(forKey: rootsKey) ?? []
        rootURLs = stored
            .map { URL(fileURLWithPath: $0, isDirectory: true).standardizedFileURL.resolvingSymlinksInPath() }
            .filter { PathStatus.isDirectory($0) }
        suppressSelectionPersist = true
        let storedExpanded = defaults.stringArray(forKey: expandedFoldersKey) ?? []
        expandedFolders = Set(
            storedExpanded
                .map { FolderReveal.canonical(URL(fileURLWithPath: $0, isDirectory: true)) }
                .filter { PathStatus.isDirectory($0) && contains($0) }
                .map(\.path)
        )
        if let path = defaults.string(forKey: folderKey) {
            let folder = FolderReveal.canonical(URL(fileURLWithPath: path, isDirectory: true))
            if PathStatus.isDirectory(folder) {
                selectedFolder = folder
                revealFolderAncestors(folder)
            }
        }
        if let fileURL = restoredMainFile() {
            revealFolderAncestors(fileURL.deletingLastPathComponent())
        }
        suppressSelectionPersist = false
        if rootURLs.count != stored.count {
            persist()
        }
    }

    func rememberMainFile(_ url: URL?) {
        if let url {
            defaults.set(url.standardizedFileURL.path, forKey: fileKey)
        } else {
            defaults.removeObject(forKey: fileKey)
        }
    }

    func restoredMainFile() -> URL? {
        guard let path = defaults.string(forKey: fileKey) else { return nil }
        let url = URL(fileURLWithPath: path).standardizedFileURL
        guard PathStatus.occupied(url),
              url.pathExtension.lowercased() == "excalidraw",
              contains(url.deletingLastPathComponent())
        else { return nil }
        return url
    }

    func refresh() {
        scanning = true
        let urls = rootURLs
        Task.detached { [urls] in
            let snapshot = WorkspaceScanner.snapshot(roots: urls)
            await MainActor.run {
                if let selected = self.selectedFolder, !self.contains(selected) {
                    self.selectedFolder = nil
                }
                if self.selectedFolder == nil {
                    self.selectedFolder = Self.defaultFolder(in: snapshot.trees) ?? urls.first
                } else if let selected = self.selectedFolder,
                          self.isRoot(selected),
                          let child = snapshot.trees
                              .first(where: { $0.url.path == selected.standardizedFileURL.path })?
                              .children.first?.url
                {
                    self.selectedFolder = child
                }
                if let selected = self.selectedFolder {
                    self.expandedFolders.formUnion(
                        FolderReveal.ancestorPaths(of: FolderReveal.canonical(selected).path, in: snapshot.trees)
                    )
                }
                self.roots = snapshot.trees
                self.canvasesByFolder = snapshot.canvasesByFolder
                self.scanning = false
                self.onRefreshed()
            }
        }
    }

    private static func defaultFolder(in trees: [FolderNode]) -> URL? {
        for tree in trees {
            if let firstChild = tree.children.first {
                return firstChild.url
            }
        }
        return trees.first?.url
    }

    func addRoot(_ url: URL) {
        let folder = url.standardizedFileURL.resolvingSymlinksInPath()
        guard PathStatus.isDirectory(folder) else { return }
        if !rootURLs.contains(where: { $0.path == folder.path }) {
            rootURLs.append(folder)
            persist()
        }
        selectedFolder = folder
        refresh()
    }

    func switchRoot(to url: URL) {
        let folder = url.standardizedFileURL.resolvingSymlinksInPath()
        guard PathStatus.isDirectory(folder) else { return }
        rootURLs = [folder]
        expandedFolders = []
        selectedFolder = folder
        rememberMainFile(nil)
        persist()
        refresh()
    }

    func removeRoot(_ url: URL) {
        rootURLs.removeAll { $0.path == url.path }
        if selectedFolder?.path == url.path {
            selectedFolder = rootURLs.first
        }
        persist()
        refresh()
    }

    func canvases(in folder: URL?) -> [CanvasFile] {
        guard let folder else { return [] }
        let key = folder.standardizedFileURL.path
        if let cached = canvasesByFolder[key] {
            return cached
        }
        return WorkspaceScanner.canvases(in: folder)
    }

    func createCanvas(in folder: URL) async throws -> URL {
        try protect(folder, writingInside: true)
        _ = await fileGuard?.prepareFileOperation(affecting: folder)
        let url = try FileNameRules.uniqueCanvasURL(in: folder)
        try AtomicFileWriter.write(emptyCanvasData(), to: url)
        refresh()
        return url
    }

    func createFolder(in folder: URL) async throws -> URL {
        try protect(folder, writingInside: true)
        let url = try FileNameRules.uniqueFolderURL(in: folder)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        refresh()
        return url
    }

    func rename(_ url: URL, to proposed: String) async throws -> URL {
        try protect(url, writingInside: false)
        _ = await fileGuard?.prepareFileOperation(affecting: url)
        let isCanvas = url.pathExtension.lowercased() == "excalidraw"
        let name = try isCanvas ? FileNameRules.canvasFileName(from: proposed) : proposed
        try FileNameRules.validate(name)
        let destination = url.deletingLastPathComponent().appendingPathComponent(name)
        if destination.path != url.path, PathStatus.occupied(destination) {
            throw FolioError.alreadyExists(destination.path)
        }
        if destination.path != url.path {
            try FileManager.default.moveItem(at: url, to: destination)
            fileGuard?.noteMoved(from: url, to: destination)
        }
        refresh()
        return destination
    }

    func move(_ url: URL, into folder: URL) async throws -> URL {
        try protect(url, writingInside: false)
        guard case let .move(destination) = try WorkspaceMove.plan(item: url, into: folder, occupied: PathStatus.occupied) else {
            return url
        }
        guard await fileGuard?.prepareFileOperation(affecting: url) ?? true else {
            throw FolioError.moveBlockedByConflict
        }
        if PathStatus.occupied(destination) {
            throw FolioError.alreadyExists(destination.path)
        }
        try FileManager.default.moveItem(at: url, to: destination)
        fileGuard?.noteMoved(from: url, to: destination)
        retargetAfterMove(from: url, to: destination)
        applyImmediateCanvasMove(from: url, to: destination)
        refresh()
        return destination
    }

    func clearPendingReveal() {
        pendingReveal = nil
    }

    func trash(_ url: URL) async throws {
        try protect(url, writingInside: false)
        _ = await fileGuard?.prepareFileOperation(affecting: url)
        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
        fileGuard?.noteDeleted(url)
        refresh()
    }

    func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func isRoot(_ url: URL) -> Bool {
        rootURLs.contains { $0.path == url.standardizedFileURL.path }
    }

    private func protect(_ url: URL, writingInside: Bool) throws {
        if !writingInside, isRoot(url) {
            throw FolioError.rootIsProtected
        }
    }

    private func contains(_ folder: URL) -> Bool {
        let path = folder.standardizedFileURL.path
        return rootURLs.contains { root in
            path == root.path || path.hasPrefix(root.path + "/")
        }
    }

    private func persist() {
        defaults.set(rootURLs.map(\.path), forKey: rootsKey)
    }

    func setFolderExpanded(_ url: URL, _ isExpanded: Bool) {
        let path = FolderReveal.canonical(url).path
        if isExpanded {
            expandedFolders.insert(path)
        } else {
            expandedFolders.remove(path)
        }
    }

    private func revealFolderAncestors(_ folder: URL) {
        let ancestors = FolderReveal.ancestorPaths(of: folder, under: rootURLs)
        guard !ancestors.isEmpty else { return }
        let missing = ancestors.filter { !expandedFolders.contains($0) }
        guard !missing.isEmpty else { return }
        expandedFolders.formUnion(missing)
    }

    private func persistSelection() {
        guard !suppressSelectionPersist else { return }
        if let selectedFolder {
            defaults.set(selectedFolder.standardizedFileURL.path, forKey: folderKey)
        } else {
            defaults.removeObject(forKey: folderKey)
        }
    }

    private func persistExpandedFolders() {
        guard !suppressSelectionPersist else { return }
        defaults.set(expandedFolders.sorted(), forKey: expandedFoldersKey)
    }
}

private extension WorkspaceStore {
    func retargetAfterMove(from url: URL, to destination: URL) {
        let source = FolderReveal.canonical(url)
        let isDirectory = PathStatus.isDirectory(destination)
        let target = URL(fileURLWithPath: FolderReveal.canonical(destination).path, isDirectory: isDirectory)
        if let selectedFolder {
            let next = ExcalidrawReferences.relocated(selectedFolder, from: source, to: target)
            if next.path != selectedFolder.path {
                self.selectedFolder = URL(fileURLWithPath: next.path, isDirectory: true)
            }
        }
        let rewritten = Set(expandedFolders.map { path in
            let folder = URL(fileURLWithPath: path, isDirectory: true)
            return ExcalidrawReferences.relocated(folder, from: source, to: target).path
        })
        if rewritten != expandedFolders {
            expandedFolders = rewritten
        }
        guard isDirectory else { return }
        expandedFolders.formUnion(FolderReveal.ancestorPaths(of: target, under: rootURLs))
        pendingReveal = target
    }

    func applyImmediateCanvasMove(from url: URL, to destination: URL) {
        guard !PathStatus.isDirectory(destination) else { return }
        let source = FolderReveal.canonical(url)
        let target = FolderReveal.canonical(destination)
        let sourceFolderKey = source.deletingLastPathComponent().path
        let destinationFolderKey = target.deletingLastPathComponent().path
        var movedFile: CanvasFile?
        if var sourceList = canvasesByFolder[sourceFolderKey] {
            let sourcePath = source.path
            if let index = sourceList.firstIndex(where: { FolderReveal.canonical($0.url).path == sourcePath }) {
                let existing = sourceList.remove(at: index)
                movedFile = CanvasFile(url: target, name: existing.name, modified: existing.modified)
                canvasesByFolder[sourceFolderKey] = sourceList
            }
        }
        let values = try? target.resourceValues(forKeys: [.contentModificationDateKey])
        let entry = movedFile ?? CanvasFile(
            url: target,
            name: target.deletingPathExtension().lastPathComponent,
            modified: values?.contentModificationDate
        )
        let parent = target.deletingLastPathComponent()
        var targetList = canvasesByFolder[destinationFolderKey] ?? WorkspaceScanner.canvases(in: parent)
        targetList.removeAll { FolderReveal.canonical($0.url).path == target.path }
        targetList.append(entry)
        canvasesByFolder[destinationFolderKey] = CanvasOrder.byRecency(targetList)
    }
}
