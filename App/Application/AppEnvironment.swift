import AppKit
import Foundation
import SwiftUI

@MainActor
final class AppEnvironment: ObservableObject {
    let workspace: WorkspaceStore
    let documents: DocumentCoordinator
    let library: ExcalidrawLibraryStore
    let thumbnails: ExcalidrawThumbnailer
    let server: LoopbackAssetServer
    private let watcher = DirectoryWatcher()
    private let searchEngine: WorkspaceSearchEngine
    private var searchTask: Task<Void, Never>?
    private var started = false
    private var pendingOpens: [URL] = []

    @Published var searchQuery = ""
    @Published var searchHits: [SearchHit] = []
    @Published var sidebarCollapsed = false
    @Published var listCollapsed = false
    @Published var renaming: URL?
    @Published var renameText = ""
    @Published var exportTarget: FileIdentity?
    @Published var alertMessage: String?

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
    }

    func start() {
        guard !started else { return }
        started = true
        NSApp.applicationIconImage = NSImage(named: "AppIcon")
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
        watcher.onPaths = { [weak self] _ in
            Task { @MainActor in self?.documents.noteDiskChanges() }
        }
        watcher.start(paths: workspace.rootURLs.map(\.path))
        let queued = pendingOpens
        pendingOpens.removeAll()
        for url in queued {
            openFromFinder(url)
        }
        NotificationCenter.default.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.restartServer() }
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

    func updateSearch(_ query: String) {
        searchQuery = query
        if !query.isEmpty {
            listCollapsed = false
        }
        searchTask?.cancel()
        let roots = workspace.rootURLs
        searchTask = Task {
            await searchEngine.search(query: query, roots: roots)
            if Task.isCancelled {
                return
            }
            searchHits = await searchEngine.published
        }
    }

    func clearSearch() {
        searchQuery = ""
        searchHits = []
        searchTask?.cancel()
    }

    func newCanvas() {
        guard let folder = workspace.selectedFolder else { return }
        Task { await create(in: folder, canvas: true) }
    }

    func newFolder() {
        guard let folder = workspace.selectedFolder else { return }
        Task { await create(in: folder, canvas: false) }
    }

    func beginRename(_ url: URL) {
        renaming = url
        renameText = url.lastPathComponent
    }

    func commitRename() {
        guard let url = renaming else { return }
        let proposed = renameText
        renaming = nil
        Task {
            do {
                _ = try await workspace.rename(url, to: proposed)
            } catch {
                alertMessage = error.localizedDescription
            }
        }
    }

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
            beginRename(url)
        } catch {
            alertMessage = error.localizedDescription
        }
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
