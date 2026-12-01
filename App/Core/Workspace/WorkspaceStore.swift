import AppKit
import Foundation

@MainActor
protocol WorkspaceFileGuard: AnyObject {
    func prepareFileOperation(affecting url: URL) async
    func noteMoved(from: URL, to: URL)
    func noteDeleted(_ url: URL)
}

@MainActor
final class WorkspaceStore: ObservableObject {
    @Published private(set) var roots: [FolderNode] = []
    @Published private(set) var rootURLs: [URL] = []
    @Published private(set) var scanning = false
    @Published var selectedFolder: URL?
    weak var fileGuard: WorkspaceFileGuard?
    var emptyCanvasData: () throws -> Data
    private let defaults: UserDefaults
    private let rootsKey = "workspaceRoots"

    init(defaults: UserDefaults = AppLocations.preferences, emptyCanvasData: @escaping () throws -> Data = { Data("{}".utf8) }) {
        self.defaults = defaults
        self.emptyCanvasData = emptyCanvasData
        let stored = defaults.stringArray(forKey: rootsKey) ?? []
        rootURLs = stored
            .map { URL(fileURLWithPath: $0, isDirectory: true).standardizedFileURL.resolvingSymlinksInPath() }
            .filter { PathStatus.isDirectory($0) }
        if rootURLs.count != stored.count {
            persist()
        }
    }

    func refresh() {
        scanning = true
        let urls = rootURLs
        Task.detached { [urls] in
            let trees = urls.map { WorkspaceScanner.folderTree(root: $0) }
            await MainActor.run {
                self.roots = trees
                if self.selectedFolder == nil {
                    self.selectedFolder = urls.first
                }
                self.scanning = false
            }
        }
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
        return WorkspaceScanner.canvases(in: folder)
    }

    func createCanvas(in folder: URL) async throws -> URL {
        try protect(folder, writingInside: true)
        await fileGuard?.prepareFileOperation(affecting: folder)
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
        await fileGuard?.prepareFileOperation(affecting: url)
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
        try FileNameRules.rejectMove(of: url, into: folder)
        await fileGuard?.prepareFileOperation(affecting: url)
        let destination = folder.appendingPathComponent(url.lastPathComponent)
        if PathStatus.occupied(destination) {
            throw FolioError.alreadyExists(destination.path)
        }
        try FileManager.default.moveItem(at: url, to: destination)
        fileGuard?.noteMoved(from: url, to: destination)
        if selectedFolder?.path == url.path {
            selectedFolder = destination
        }
        refresh()
        return destination
    }

    func trash(_ url: URL) async throws {
        try protect(url, writingInside: false)
        await fileGuard?.prepareFileOperation(affecting: url)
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

    private func persist() {
        defaults.set(rootURLs.map(\.path), forKey: rootsKey)
    }
}
