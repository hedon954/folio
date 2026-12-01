import AppKit
import SwiftUI

struct MainSplitView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var environment: AppEnvironment
    @ObservedObject var workspace: WorkspaceStore
    @ObservedObject var documents: DocumentCoordinator
    @ObservedObject var updates: AppUpdateCenter
    let onOpenSettings: () -> Void
    let onShowUpdateSettings: () -> Void
    @Environment(\.openWindow) private var openWindow
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    init(
        environment: AppEnvironment,
        updates: AppUpdateCenter,
        onOpenSettings: @escaping () -> Void = {},
        onShowUpdateSettings: @escaping () -> Void = {}
    ) {
        self.environment = environment
        workspace = environment.workspace
        documents = environment.documents
        self.updates = updates
        self.onOpenSettings = onOpenSettings
        self.onShowUpdateSettings = onShowUpdateSettings
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarPane(environment: environment)
                .navigationSplitViewColumnWidth(min: 190, ideal: 224, max: 300)
        } content: {
            CanvasBrowser(environment: environment, files: visibleFiles)
                .navigationSplitViewColumnWidth(min: 240, ideal: 276, max: 360)
        } detail: {
            detail
        }
        .navigationSplitViewStyle(.balanced)
        .background(WindowIdentifying(token: "FolioMain"))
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
        .onChange(of: environment.sidebarCollapsed) { _, _ in
            syncVisibility()
        }
        .onChange(of: environment.listCollapsed) { _, _ in
            syncVisibility()
        }
        .onAppear { environment.start() }
    }

    private func syncVisibility() {
        if environment.listCollapsed {
            columnVisibility = .detailOnly
        } else if environment.sidebarCollapsed {
            columnVisibility = .doubleColumn
        } else {
            columnVisibility = .all
        }
    }

    private var detail: some View {
        VStack(spacing: 0) {
            if updates.showsBanner, case let .available(offer) = updates.status {
                HStack(spacing: 12) {
                    Image(systemName: "arrow.down.circle")
                    Text("Version \(offer.version) is available")
                    Spacer()
                    Button("Later") { updates.showsBanner = false }
                    Button("View", action: onShowUpdateSettings)
                        .buttonStyle(.borderedProminent)
                }
                .controlSize(.small)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
            if environment.searchVisible {
                searchBar
            }
            if workspace.rootURLs.isEmpty {
                welcome
            } else if documents.activeMainTab == nil {
                emptyCanvasSelection
            } else {
                canvasColumn
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(FolioPalette.pageSurface(colorScheme))
        .toolbar {
            detailToolbar
        }
    }

    @ToolbarContentBuilder
    private var detailToolbar: some ToolbarContent {
        if #available(macOS 26.0, *) {
            ToolbarItem(placement: .primaryAction) {
                Button(action: environment.newCanvas) {
                    Label("New Canvas", systemImage: "square.and.pencil")
                }
                .disabled(workspace.rootURLs.isEmpty)
                .help("New Canvas")
            }
            ToolbarSpacer(.flexible)
            ToolbarItemGroup(placement: .primaryAction) {
                exportButton
                moreMenu
            }
            ToolbarSpacer(.fixed)
            ToolbarItem(placement: .primaryAction) {
                searchButton
            }
        } else {
            ToolbarItem(placement: .primaryAction) {
                Button(action: environment.newCanvas) {
                    Label("New Canvas", systemImage: "square.and.pencil")
                }
                .disabled(workspace.rootURLs.isEmpty)
                .help("New Canvas")
            }
            ToolbarItemGroup(placement: .primaryAction) {
                exportButton
                moreMenu
                searchButton
            }
        }
    }

    private var exportButton: some View {
        Button {
            environment.exportTarget = documents.activeMainTab
        } label: {
            Label("Export", systemImage: "square.and.arrow.up")
        }
        .disabled(documents.activeMainTab == nil)
        .help("Export…")
    }

    private var moreMenu: some View {
        Menu {
            if let session = environment.activeSession() {
                Button("Zoom to Fit") { session.command("zoomToFit") }
                Button("Toggle Library") { session.command("toggleLibrary") }
                Button("Open in New Window") {
                    if let id = documents.activeMainTab {
                        documents.moveToNewWindow(id)
                    }
                }
                Divider()
            }
            Button(environment.listCollapsed ? "Show Canvas List" : "Hide Canvas List") {
                environment.listCollapsed.toggle()
            }
            Divider()
            Button("Import Library…", action: environment.importLibrary)
            Button("Export Library…", action: environment.exportLibrary)
            Divider()
            Button("New Folder", action: environment.newFolder)
            Button("Add Folder…", action: environment.addFolder)
            Divider()
            Button("Settings…", action: onOpenSettings)
            if updates.repository != nil {
                Button("Check for Updates…") {
                    onShowUpdateSettings()
                    Task { await updates.checkManually() }
                }
                .disabled(updates.isBusy)
            }
        } label: {
            Label("More", systemImage: "ellipsis")
        }
        .menuIndicator(.hidden)
        .help("More Actions")
    }

    private var searchButton: some View {
        Button(action: environment.toggleSearch) {
            Label("Search", systemImage: "magnifyingglass")
        }
        .help("Search Workspace")
    }

    private var canvasColumn: some View {
        VStack(spacing: 0) {
            if let identity = documents.activeMainTab, let session = documents.session(identity) {
                SessionStatusHeader(session: session)
            }
            ConditionalTabBar(
                tabs: documents.mainTabs,
                active: documents.activeMainTab,
                title: { documents.session($0)?.url.deletingPathExtension().lastPathComponent ?? "" },
                select: { documents.focus($0) },
                close: { identity in Task { _ = await documents.close(identity: identity) } },
                detach: { documents.moveToNewWindow($0) }
            )
            if let identity = documents.activeMainTab, let session = documents.session(identity) {
                CanvasDetailPane(session: session, onSaveAs: { saveAs(session) })
                    .id(identity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var welcome: some View {
        VStack(spacing: 12) {
            Image(systemName: "square.and.pencil")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("Folio")
                .font(.title2.weight(.semibold))
            Text("Add a folder of Excalidraw drawings to get started.")
                .foregroundStyle(.secondary)
            Button("Add Folder…", action: environment.addFolder)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyCanvasSelection: some View {
        VStack(spacing: 10) {
            Image(systemName: "scribble.variable")
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            Text("Select a canvas or create a new one")
                .font(.callout)
                .foregroundStyle(.secondary)
            Button("New Canvas", action: environment.newCanvas)
                .buttonStyle(.bordered)
                .controlSize(.regular)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            WorkspaceSearchField(
                text: searchText,
                placeholder: String(localized: "Search canvases by name or text…"),
                onCancel: { environment.clearSearch() }
            )
            Button("Done", action: environment.clearSearch)
                .buttonStyle(.plain)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }

    private var searchText: Binding<String> {
        Binding(
            get: { environment.searchQuery },
            set: { environment.updateSearch($0) }
        )
    }

    private var visibleFiles: [CanvasFile] {
        let trimmed = environment.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return environment.searchHits.map { hit in
                CanvasFile(url: hit.url, name: hit.title, modified: nil)
            }
        }
        return workspace.canvases(in: workspace.selectedFolder)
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
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let previous = session.identity
        guard let newIdentity = session.saveAs(to: url) else { return }
        documents.adopt(session, replacing: previous)
        documents.focus(newIdentity)
        workspace.refresh()
    }
}

struct SessionStatusHeader: View {
    @ObservedObject var session: DocumentSession

    var body: some View {
        Text("\(session.url.deletingPathExtension().lastPathComponent) · \(session.statusLine)")
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .padding(.top, 2)
            .padding(.bottom, 4)
    }
}

struct CanvasDetailPane: View {
    @ObservedObject var session: DocumentSession
    let onSaveAs: () -> Void

    var body: some View {
        ZStack(alignment: .top) {
            WebViewContainer(webView: session.runtime.view)
            if session.sync.phase == .conflict {
                ConflictBanner(
                    onSaveAs: onSaveAs,
                    onLoadDisk: { session.loadDiskVersion() },
                    onKeepCanvas: { Task { await session.keepCanvasVersion() } },
                    canLoadDisk: PathStatus.occupied(session.url)
                )
            }
            if let error = session.loadError {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(.red)
                    Text(error)
                        .font(.callout)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                .padding(12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension FileIdentity: Identifiable {
    var id: String {
        token
    }
}
