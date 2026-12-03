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
        let files = visibleFiles
        let idealSidebarWidth = ColumnWidthPolicy.sidebarWidth(roots: workspace.roots)
        let idealListWidth = ColumnWidthPolicy.listWidth(
            folderName: workspace.selectedFolder?.lastPathComponent,
            files: files
        )
        NavigationSplitView {
            SidebarPane(environment: environment, onOpenSettings: onOpenSettings)
                .navigationSplitViewColumnWidth(
                    min: ColumnWidthPolicy.sidebarMin,
                    ideal: idealSidebarWidth,
                    max: ColumnWidthPolicy.sidebarMax
                )
        } content: {
            CanvasBrowser(environment: environment, files: files)
                .navigationSplitViewColumnWidth(
                    min: ColumnWidthPolicy.listMin,
                    ideal: idealListWidth,
                    max: ColumnWidthPolicy.listMax
                )
        } detail: {
            detail
        }
        .navigationSplitViewStyle(.balanced)
        .background(WindowIdentifying(token: "FolioMain"))
        .background(
            SplitViewControllerHost(
                splitPane: environment.splitPane,
                idealSidebarWidth: idealSidebarWidth,
                idealListWidth: idealListWidth,
                hasWorkspaceContent: !workspace.roots.isEmpty
            )
        )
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
        .background(FolioPalette.pageSurface(colorScheme).ignoresSafeArea(edges: .top))
        .hideWindowToolbarBackground()
        .toolbar {
            detailToolbar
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
                CanvasDetailPane(session: session, onSaveAs: { saveAs(session) })
                    .id(session.sessionID)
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
            Text("Select an Excalidraw file or create a new one")
                .font(.callout)
                .foregroundStyle(.secondary)
            Button("New Excalidraw", action: environment.newCanvas)
                .buttonStyle(.bordered)
                .controlSize(.regular)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            WorkspaceSearchField(
                text: searchText,
                placeholder: String(localized: "Search Excalidraw files by name or text…"),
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

extension MainSplitView {
    @ToolbarContentBuilder
    var detailToolbar: some ToolbarContent {
        if #available(macOS 26.0, *) {
            DetailShowListToolbar(splitPane: environment.splitPane)
            ToolbarItem(placement: .primaryAction) {
                Button(action: environment.newCanvas) {
                    Label("New Excalidraw", systemImage: "square.and.pencil")
                }
                .disabled(workspace.rootURLs.isEmpty)
                .help("New Excalidraw")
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
            DetailShowListToolbar(splitPane: environment.splitPane)
            ToolbarItem(placement: .primaryAction) {
                Button(action: environment.newCanvas) {
                    Label("New Excalidraw", systemImage: "square.and.pencil")
                }
                .disabled(workspace.rootURLs.isEmpty)
                .help("New Excalidraw")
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
            ListToggleMenuButton(splitPane: environment.splitPane)
            Divider()
            Button("Import Library…", action: environment.importLibrary)
            Button("Export Library…", action: environment.exportLibrary)
            Divider()
            Button("New Folder", action: environment.newFolder)
            Button("Add Folder…", action: environment.addFolder)
            if updates.repository != nil {
                Divider()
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
}

private struct DetailShowListToolbar: ToolbarContent {
    @ObservedObject var splitPane: SplitPaneState

    var body: some ToolbarContent {
        if splitPane.listCollapsed {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    splitPane.setListCollapsed(false)
                } label: {
                    Label("Show Excalidraw List", systemImage: "sidebar.left")
                }
                .help("Show Excalidraw List")
            }
        }
    }
}

private struct ListToggleMenuButton: View {
    @ObservedObject var splitPane: SplitPaneState

    var body: some View {
        Button(splitPane.listCollapsed ? "Show Excalidraw List" : "Hide Excalidraw List") {
            splitPane.toggleListCollapsed()
        }
    }
}

struct CanvasDetailPane: View {
    @ObservedObject var session: DocumentSession
    let onSaveAs: () -> Void

    var body: some View {
        VStack(spacing: 0) {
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
                        Button("Reload") { session.reload() }
                            .controlSize(.small)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                    .padding(12)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack(spacing: 8) {
                Text(displayPath)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(displayPath)
                Spacer(minLength: 8)
                Image(systemName: statusSymbol(session))
                    .font(.caption)
                    .foregroundStyle(session.sync.phase == .conflict ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                Text(session.statusLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 18)
        }
    }

    private var displayPath: String {
        let path = session.url.path
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        if path == home {
            return "~"
        }
        let prefix = home + "/"
        if path.hasPrefix(prefix) {
            return "~/" + path.dropFirst(prefix.count)
        }
        return path
    }

    private func statusSymbol(_ session: DocumentSession) -> String {
        switch session.sync.phase {
        case .saving, .dirty, .closing:
            "arrow.triangle.2.circlepath"
        case .conflict:
            "exclamationmark.triangle.fill"
        case .clean:
            "checkmark.circle.fill"
        }
    }
}

extension FileIdentity: Identifiable {
    var id: String {
        token
    }
}
