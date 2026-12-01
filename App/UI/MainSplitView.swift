import AppKit
import SwiftUI

struct MainSplitView: View {
    @ObservedObject var environment: AppEnvironment
    @ObservedObject var workspace: WorkspaceStore
    @ObservedObject var documents: DocumentCoordinator
    @Environment(\.openWindow) private var openWindow

    init(environment: AppEnvironment) {
        self.environment = environment
        workspace = environment.workspace
        documents = environment.documents
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                if !environment.sidebarCollapsed {
                    SidebarPane(environment: environment).frame(width: 240)
                    Divider()
                }
                content
            }
            statusBar
        }
        .background(WindowIdentifying(token: "FolioMain"))
        .toolbar { toolbar }
        .alert("Folio", isPresented: alertShown) {
            Button("OK", role: .cancel) { environment.alertMessage = nil }
        } message: {
            Text(environment.alertMessage ?? "")
        }
        .sheet(item: exportBinding) { identity in
            if let session = documents.session(identity) {
                ExportSheet(session: session) { environment.exportTarget = nil }
            }
        }
        .onChange(of: workspace.selectedFolder) { _, _ in
            environment.clearSearch()
        }
        .onChange(of: documents.standalone) { _, identities in
            for identity in identities {
                openWindow(value: identity)
            }
        }
        .onAppear { environment.start() }
    }

    @ViewBuilder
    private var content: some View {
        if workspace.rootURLs.isEmpty {
            welcome
        } else if documents.activeMainTab == nil {
            CanvasBrowser(environment: environment, files: visibleFiles, showsGrid: true)
        } else {
            if !environment.listCollapsed, environment.searchQuery.isEmpty {
                CanvasBrowser(environment: environment, files: visibleFiles, showsGrid: false)
                    .frame(width: 260)
                Divider()
            }
            canvasColumn
        }
    }

    private var canvasColumn: some View {
        VStack(spacing: 0) {
            ConditionalTabBar(
                tabs: documents.mainTabs,
                active: documents.activeMainTab,
                title: { documents.session($0)?.url.deletingPathExtension().lastPathComponent ?? "" },
                select: { documents.focus($0) },
                close: { identity in Task { _ = await documents.close(identity: identity) } },
                detach: { documents.moveToNewWindow($0) }
            )
            if let identity = documents.activeMainTab, let session = documents.session(identity) {
                ZStack(alignment: .top) {
                    WebViewContainer(webView: session.runtime.view)
                    if session.sync.phase == .conflict {
                        ConflictBanner(
                            onSaveAs: { saveAs(session) },
                            onLoadDisk: { session.loadDiskVersion() },
                            onKeepCanvas: { Task { await session.keepCanvasVersion() } },
                            canLoadDisk: PathStatus.occupied(session.url)
                        )
                    }
                    if let error = session.loadError {
                        Text(error).padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var welcome: some View {
        VStack(spacing: 12) {
            Text("Folio").font(.largeTitle)
            Text("Add a folder of Excalidraw drawings.")
            Button("Add Folder…") { environment.addFolder() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var statusBar: some View {
        HStack {
            if environment.sidebarCollapsed {
                Button { environment.sidebarCollapsed = false } label: { Image(systemName: "sidebar.leading") }
                    .buttonStyle(.borderless)
            }
            if environment.listCollapsed {
                Button { environment.listCollapsed = false } label: { Image(systemName: "list.bullet") }
                    .buttonStyle(.borderless)
            }
            Text(statusText).font(.caption).foregroundStyle(.secondary)
            Spacer()
            if let session = environment.activeSession() {
                Text(session.url.path).font(.caption).lineLimit(1).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(.bar)
    }

    private var toolbar: some ToolbarContent {
        ToolbarItemGroup {
            TextField("Search", text: Binding(
                get: { environment.searchQuery },
                set: { environment.updateSearch($0) }
            ))
            .textFieldStyle(.roundedBorder)
            .frame(width: 220)
            Button("New Canvas", action: environment.newCanvas)
            Button { environment.listCollapsed.toggle() } label: { Image(systemName: "rectangle.split.2x1") }
                .help("Collapse canvas list")
        }
    }

    private var visibleFiles: [CanvasFile] {
        if !environment.searchQuery.isEmpty {
            return environment.searchHits.map { hit in
                CanvasFile(url: hit.url, name: hit.title, modified: nil)
            }
        }
        return workspace.canvases(in: workspace.selectedFolder)
    }

    private var statusText: String {
        if !environment.searchQuery.isEmpty {
            return String(localized: "Search")
        }
        return environment.activeSession()?.statusLine ?? ""
    }

    private var alertShown: Binding<Bool> {
        Binding(get: { environment.alertMessage != nil }, set: {
            if !$0 {
                environment.alertMessage = nil
            }
        })
    }

    private var exportBinding: Binding<FileIdentity?> {
        Binding(get: { environment.exportTarget }, set: { environment.exportTarget = $0 })
    }

    private func saveAs(_ session: DocumentSession) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = session.url.lastPathComponent
        guard panel.runModal() == .OK, let url = panel.url, let newIdentity = session.saveAs(to: url) else { return }
        documents.noteMoved(from: session.url, to: url)
        documents.focus(newIdentity)
    }
}

extension FileIdentity: Identifiable {
    var id: String {
        token
    }
}
