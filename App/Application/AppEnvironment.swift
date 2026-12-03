import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class AppEnvironment: ObservableObject {
    let workspace: WorkspaceStore
    let documents: DocumentCoordinator
    let library: ExcalidrawLibraryStore
    let thumbnails: ExcalidrawThumbnailer
    let server: LoopbackAssetServer
    let splitPane = SplitPaneState()
    private let watcher = DirectoryWatcher()
    private let searchEngine: WorkspaceSearchEngine
    private var searchTask: Task<Void, Never>?
    private var started = false
    private var pendingOpens: [URL] = []
    private var pendingOpenAfterRename: URL?

    @Published var searchVisible = false
    @Published var searchQuery = ""
    @Published var searchHits: [SearchHit] = []
    @Published var renaming: URL?
    @Published var renameText = ""
    @Published var exportTarget: FileIdentity?
    @Published var alertMessage: String?
    @Published private(set) var references = ExcalidrawReferences.Catalog.empty
    private var referenceTask: Task<Void, Never>?
    private var restoredMainFile = false

    init() {
        let bundle = Bundle.main.url(forResource: "WebBundle", withExtension: nil)
            ?? URL(fileURLWithPath: "/")
        server = LoopbackAssetServer(root: bundle)
        workspace = WorkspaceStore(emptyCanvasData: { try ExcalidrawDocumentCodec.emptyData() })
        documents = DocumentCoordinator()
        library = ExcalidrawLibraryStore()
        thumbnails = ExcalidrawThumbnailer()
        searchEngine = WorkspaceSearchEngine(matcher: ExcalidrawTextIndex())
        workspace.fileGuard = documents
        documents.libraryJSON = { [library] in library.itemJSON }
        documents.onDocumentSaved = { [weak self] url in
            self?.thumbnails.invalidate(url)
            self?.workspace.refresh()
            self?.scheduleReferenceScan()
        }
        documents.onFileMoved = { [weak self] from, to in
            self?.rewriteReferences(from: from, to: to)
        }
        documents.onActiveFileChange = { [weak self] url in
            self?.workspace.rememberMainFile(url)
        }
        workspace.onRefreshed = { [weak self] in
            self?.restoreMainFileIfNeeded()
            self?.scheduleReferenceScan()
        }
    }

    func start() {
        guard !started else { return }
        started = true
        do {
            try server.start()
        } catch {
            alertMessage = error.localizedDescription
        }
        if let base = server.baseURL() {
            documents.pageBase = base
            thumbnails.configure(pageBase: base)
        }
        workspace.refresh()
        watcher.onPaths = { [weak self] paths in
            Task { @MainActor in
                guard let self else { return }
                self.documents.noteDiskChanges()
                self.workspace.refresh()
                for path in paths where path.lowercased().hasSuffix(".excalidraw") {
                    self.thumbnails.invalidate(URL(fileURLWithPath: path))
                }
            }
        }
        watcher.start(paths: workspace.rootURLs.map(\.path))
        let queued = pendingOpens
        pendingOpens.removeAll()
        if !queued.isEmpty {
            restoredMainFile = true
        }
        for url in queued {
            openFromFinder(url)
        }
        NotificationCenter.default.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.restartServer() }
        }
        NotificationCenter.default.addObserver(
            forName: NSLocale.currentLocaleDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.documents.broadcastLanguage() }
        }
    }

    func queueOrOpen(_ urls: [URL]) {
        guard started, server.baseURL() != nil else {
            pendingOpens.append(contentsOf: urls)
            return
        }
        for url in urls {
            openFromFinder(url)
        }
    }

    func openFromFinder(_ url: URL) {
        guard url.pathExtension.lowercased() == "excalidraw" else { return }
        let folder = url.deletingLastPathComponent()
        workspace.addRoot(folder)
        workspace.selectedFolder = folder
        _ = documents.open(url: url, placement: .current)
        watcher.start(paths: workspace.rootURLs.map(\.path))
    }

    func setListCollapsed(_ collapsed: Bool) {
        splitPane.setListCollapsed(collapsed)
    }

    func toggleListCollapsed() {
        splitPane.toggleListCollapsed()
    }

    func toggleSearch() {
        if searchVisible {
            clearSearch()
        } else {
            searchVisible = true
            setListCollapsed(false)
        }
    }

    func updateSearch(_ query: String) {
        searchQuery = query
        if !query.isEmpty {
            searchVisible = true
            setListCollapsed(false)
        }
        searchTask?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            searchHits = []
            return
        }
        let roots = workspace.rootURLs
        searchTask = Task {
            await searchEngine.search(query: trimmed, roots: roots)
            if Task.isCancelled {
                return
            }
            searchHits = await searchEngine.published
        }
    }

    func clearSearch() {
        searchVisible = false
        searchQuery = ""
        searchHits = []
        searchTask?.cancel()
    }

    func newCanvas() {
        guard let folder = workspace.selectedFolder ?? workspace.rootURLs.first else { return }
        workspace.selectedFolder = folder
        setListCollapsed(false)
        Task { await create(in: folder, canvas: true) }
    }

    func newFolder() {
        guard let folder = workspace.selectedFolder ?? workspace.rootURLs.first else { return }
        newFolder(in: folder)
    }

    func newFolder(in folder: URL) {
        splitPane.revealForNewFolder()
        Task { await create(in: folder, canvas: false) }
    }

    func rootForBlankMenu() -> URL? {
        if let selected = workspace.selectedFolder {
            let path = selected.standardizedFileURL.path
            if let root = workspace.rootURLs.first(where: { path == $0.path || path.hasPrefix($0.path + "/") }) {
                return root
            }
        }
        return workspace.rootURLs.first
    }

    func beginRename(_ url: URL) {
        renaming = url.standardizedFileURL
        renameText = url.lastPathComponent
    }

    func isRenaming(_ url: URL) -> Bool {
        renaming?.path == url.standardizedFileURL.path
    }

    func cancelRename() {
        let pending = pendingOpenAfterRename
        pendingOpenAfterRename = nil
        renaming = nil
        if let pending, PathStatus.occupied(pending) {
            _ = documents.open(url: pending, placement: .current)
        }
    }

    func commitRename() {
        guard let url = renaming else { return }
        let proposed = renameText
        let shouldOpen = pendingOpenAfterRename == url
        pendingOpenAfterRename = nil
        renaming = nil
        Task {
            do {
                let finalURL = try await workspace.rename(url, to: proposed)
                if shouldOpen {
                    _ = documents.open(url: finalURL, placement: .current)
                }
            } catch {
                alertMessage = error.localizedDescription
                if shouldOpen, PathStatus.occupied(url) {
                    _ = documents.open(url: url, placement: .current)
                }
            }
        }
    }

    func requestQuit() {
        Task {
            let allowed = await documents.flushForQuit()
            NSApp.reply(toApplicationShouldTerminate: allowed)
        }
    }

    func activeSession() -> DocumentSession? {
        guard let identity = documents.activeMainTab ?? documents.standalone.last else { return nil }
        return documents.session(identity)
    }

    private func create(in folder: URL, canvas: Bool) async {
        do {
            let url = try await (canvas ? workspace.createCanvas(in: folder) : workspace.createFolder(in: folder))
            let canonical = url.standardizedFileURL.resolvingSymlinksInPath()
            if canvas {
                pendingOpenAfterRename = canonical
            }
            beginRename(canonical)
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    private func restoreMainFileIfNeeded() {
        guard !restoredMainFile else { return }
        restoredMainFile = true
        guard documents.activeMainTab == nil, let url = workspace.restoredMainFile() else { return }
        workspace.selectedFolder = url.deletingLastPathComponent()
        _ = documents.open(url: url, placement: .current)
    }

    private func restartServer() {
        server.stop()
        try? server.start()
        if let base = server.baseURL() {
            documents.pageBase = base
            thumbnails.configure(pageBase: base)
        }
    }
}

extension AppEnvironment {
    func confirmTrash(_ url: URL) {
        let alert = NSAlert()
        alert.messageText = String(localized: "Move to Trash?")
        alert.informativeText = url.lastPathComponent
        alert.addButton(withTitle: String(localized: "Move to Trash"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        Task {
            do { try await workspace.trash(url) } catch { alertMessage = error.localizedDescription }
        }
    }

    func addFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            workspace.addRoot(url)
        }
        watcher.start(paths: workspace.rootURLs.map(\.path))
    }

    func switchWorkspace() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = String(localized: "Switch")
        if let current = workspace.rootURLs.first {
            panel.directoryURL = current.deletingLastPathComponent()
        }
        guard panel.runModal() == .OK, let target = panel.url else { return }
        Task {
            for tab in Array(documents.mainTabs) {
                guard await documents.close(identity: tab) else { return }
            }
            clearSearch()
            workspace.switchRoot(to: target)
            watcher.start(paths: workspace.rootURLs.map(\.path))
            scheduleReferenceScan()
        }
    }

    func importLibrary() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = []
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) else { return }
        do {
            try library.merge(data: data)
            documents.broadcastLibrary()
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func exportLibrary() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "library.excalidrawlib"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try AtomicFileWriter.write(library.exportData(), to: url)
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func saveActiveCanvasAs() {
        guard let session = activeSession() else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = session.url.lastPathComponent
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let previous = session.identity
        guard session.saveAs(to: url) != nil else { return }
        documents.adopt(session, replacing: previous)
        workspace.refresh()
    }
}

extension AppEnvironment {
    func addReference(from source: URL) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.init(filenameExtension: "excalidraw")].compactMap(\.self)
        if let root = rootForBlankMenu() {
            panel.directoryURL = root
        }
        guard panel.runModal() == .OK, let target = panel.url else { return }
        guard target.pathExtension.lowercased() == "excalidraw", isInsideWorkspace(target) else {
            alertMessage = String(localized: "Choose an Excalidraw file in the workspace.")
            return
        }
        mutateReference(in: source) { document in
            ExcalidrawReferences.add(target: target, source: source, to: &document)
        }
    }

    func removeReference(owner: URL, target: URL) {
        mutateReference(in: owner) { document in
            ExcalidrawReferences.remove(target: target, source: owner, from: &document)
            return .added
        }
    }

    func retargetReference(owner: URL, target: URL) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.init(filenameExtension: "excalidraw")].compactMap(\.self)
        if let root = rootForBlankMenu() {
            panel.directoryURL = root
        }
        guard panel.runModal() == .OK, let replacement = panel.url else { return }
        guard replacement.pathExtension.lowercased() == "excalidraw", isInsideWorkspace(replacement) else {
            alertMessage = String(localized: "Choose an Excalidraw file in the workspace.")
            return
        }
        mutateReference(in: owner) { document in
            ExcalidrawReferences.replace(target: target, with: replacement, source: owner, in: &document)
        }
    }

    private func isInsideWorkspace(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        return workspace.rootURLs.contains { path == $0.path || path.hasPrefix($0.path + "/") }
    }

    private func mutateReference(in source: URL, change: @escaping (inout ExcalidrawDocument) -> ExcalidrawReferences.Mutation) {
        let url = source.standardizedFileURL
        Task { await self.applyReferenceChange(at: url, change: change) }
    }

    private func applyReferenceChange(at url: URL, change: (inout ExcalidrawDocument) -> ExcalidrawReferences.Mutation) async {
        if let session = documents.session(at: url) {
            guard await session.flushForClose() else {
                alertMessage = String(localized: "Resolve the file conflict before changing references.")
                return
            }
        }
        guard let data = try? Data(contentsOf: url), var document = try? ExcalidrawDocumentCodec.parse(data) else {
            alertMessage = FolioError.invalidDocument.localizedDescription
            return
        }
        switch change(&document) {
        case .refersToSelf:
            alertMessage = String(localized: "An Excalidraw file cannot reference itself.")
        case .duplicate:
            break
        case .added:
            if let session = documents.session(at: url) {
                session.saveReferenceEdit(document)
            } else {
                do {
                    try AtomicFileWriter.write(document.data(), to: url)
                } catch {
                    alertMessage = error.localizedDescription
                    return
                }
            }
            scheduleReferenceScan()
        }
    }

    func scheduleReferenceScan() {
        referenceTask?.cancel()
        let roots = workspace.rootURLs
        referenceTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard !Task.isCancelled else { return }
            let catalog = await Task.detached(priority: .utility) {
                ExcalidrawReferences.catalog(roots: roots)
            }.value
            guard !Task.isCancelled, let self else { return }
            references = catalog
        }
    }

    func rewriteReferences(from oldURL: URL, to newURL: URL) {
        let roots = workspace.rootURLs
        let blocked = Set(documents.sessions.values.filter { $0.sync.phase != .clean }.map(\.url.standardizedFileURL.path))
        Task { [weak self] in
            let files = WorkspaceScanner.canvasFiles(under: roots)
            let updates: [(URL, Data)] = files.compactMap { file in
                let current = file.standardizedFileURL
                if blocked.contains(current.path) {
                    return nil
                }
                let previous = ExcalidrawReferences.previousLocation(of: current, movedFrom: oldURL, movedTo: newURL)
                guard let data = try? Data(contentsOf: current),
                      let rewritten = try? ExcalidrawReferences.rewrite(
                          data: data,
                          previousSource: previous,
                          currentSource: current,
                          movedFrom: oldURL,
                          movedTo: newURL
                      )
                else { return nil }
                return (current, rewritten)
            }
            await MainActor.run {
                guard let self else { return }
                for (url, data) in updates {
                    let outcome = CoordinatedSave.write(data, to: url, expectedHash: nil, force: true)
                    guard case let .saved(hash) = outcome,
                          let document = try? ExcalidrawDocumentCodec.parse(data)
                    else { continue }
                    self.documents.session(at: url)?.adoptReferenceFile(hash: hash, edges: ExcalidrawReferences.edges(in: document))
                }
                self.scheduleReferenceScan()
            }
        }
    }
}
