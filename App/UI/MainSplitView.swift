import AppKit
import SwiftUI

struct MainSplitView: View {
    @ObservedObject var environment: AppEnvironment
    @ObservedObject var workspace: WorkspaceStore
    @ObservedObject var documents: DocumentCoordinator
    @ObservedObject var updates: AppUpdateCenter
    let onOpenSettings: @MainActor () -> Void
    let onShowUpdateSettings: () -> Void
    @Environment(\.openWindow) private var openWindow

    init(
        environment: AppEnvironment,
        updates: AppUpdateCenter,
        onOpenSettings: @escaping @MainActor () -> Void = {},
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

    private var activeMainSession: DocumentSession? {
        documents.activeMainTab.flatMap { documents.session($0) }
    }

    private var hasUpdateBanner: Bool {
        if updates.showsBanner, case .available = updates.status {
            return true
        }
        return false
    }

    private var hasUpdateAvailable: Bool {
        if case .available = updates.status {
            return true
        }
        return false
    }

    private var detail: some View {
        ZStack(alignment: .top) {
            if workspace.rootURLs.isEmpty {
                welcome
            } else if documents.activeMainTab == nil {
                emptyCanvasSelection
            } else {
                canvasColumn
            }

            topFloatingChrome
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .toolbar {
            detailToolbar
        }
    }

    @ViewBuilder
    private var topFloatingChrome: some View {
        let showTabs = documents.mainTabs.count >= 2 && documents.activeMainTab != nil
        if showTabs || hasUpdateBanner {
            VStack(spacing: 8) {
                if updates.showsBanner, case let .available(offer) = updates.status {
                    updateOffer(offer)
                }
                if showTabs {
                    ConditionalTabBar(
                        tabs: documents.mainTabs,
                        active: documents.activeMainTab,
                        title: { documents.session($0)?.url.deletingPathExtension().lastPathComponent ?? "" },
                        select: { documents.focus($0) },
                        close: { identity in Task { _ = await documents.close(identity: identity) } },
                        detach: { documents.moveToNewWindow($0) }
                    )
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 6)
            .groupsFunctionalGlass()
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func updateOffer(_ offer: AppUpdateOffer) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.down.circle.fill")
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("Version \(offer.version) is available")
                .font(.callout.weight(.medium))
            Spacer(minLength: 12)
            Button("Later") { updates.showsBanner = false }
                .glassButton()
            Button("View", action: onShowUpdateSettings)
                .prominentGlassButton()
        }
        .controlSize(.regular)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .functionalGlass()
    }

    @ViewBuilder
    private var canvasColumn: some View {
        if let session = activeMainSession {
            let extraTopInset: CGFloat = (documents.mainTabs.count >= 2 ? 46 : 0) + (hasUpdateBanner ? 52 : 0)
            CanvasDetailPane(
                session: session,
                extraTopInset: extraTopInset,
                onSaveAs: { saveAs(session) }
            )
            .id(session.sessionID)
        }
    }

    private var welcome: some View {
        VStack(spacing: 14) {
            Image(systemName: "square.and.pencil")
                .font(.system(size: 46, weight: .light))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("Folio")
                .font(.title.weight(.semibold))
            Text("Add a folder of Excalidraw drawings to get started.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Button(action: environment.addFolder) {
                Label("Add Folder…", systemImage: "folder.badge.plus")
            }
            .prominentGlassButton()
            .controlSize(.large)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var emptyCanvasSelection: some View {
        VStack(spacing: 12) {
            Image(systemName: "scribble.variable")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            Text("Select an Excalidraw file or create a new one")
                .font(.callout)
                .foregroundStyle(.secondary)
            Button(action: environment.newCanvas) {
                Label("New Excalidraw", systemImage: "square.and.pencil")
            }
            .glassButton()
            .controlSize(.regular)
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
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
        DetailShowListToolbar(splitPane: environment.splitPane)
        if let session = activeMainSession {
            ToolbarItem(placement: .principal) {
                CanvasToolDock(session: session)
            }
        }
        if #available(macOS 26.0, *) {
            ToolbarSpacer(.flexible)
        }
        if let session = activeMainSession {
            ToolbarItemGroup(placement: .primaryAction) {
                LibraryToolbarButton(session: session)
            }
            if #available(macOS 26.0, *) {
                ToolbarSpacer(.fixed)
            }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            searchControl
            if activeMainSession == nil {
                newCanvasButton
            }
            exportButton
            moreMenu
        }
    }

    @ViewBuilder
    private var searchControl: some View {
        if environment.searchVisible {
            WorkspaceSearchField(
                text: searchText,
                placeholder: String(localized: "Search Excalidraw files by name or text…"),
                onCancel: { environment.clearSearch() }
            )
            .frame(width: 210)
        } else {
            Button(action: environment.toggleSearch) {
                Label("Search", systemImage: "magnifyingglass")
            }
            .help("Search Workspace")
        }
    }

    private var newCanvasButton: some View {
        Button(action: environment.newCanvas) {
            Label("New Excalidraw", systemImage: "square.and.pencil")
        }
        .disabled(workspace.rootURLs.isEmpty)
        .help("New Excalidraw")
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
            Button(action: environment.newCanvas) {
                Label("New Excalidraw", systemImage: "square.and.pencil")
            }
            .disabled(workspace.rootURLs.isEmpty)
            if let session = environment.activeSession() {
                Divider()
                Button {
                    session.command("zoomToFit")
                } label: {
                    Label("Zoom to Fit", systemImage: "arrow.up.left.and.down.right.magnifyingglass")
                }
                Button {
                    session.command("toggleLibrary")
                } label: {
                    Label("Toggle Library", systemImage: "books.vertical")
                }
                Button {
                    if let id = documents.activeMainTab {
                        documents.moveToNewWindow(id)
                    }
                } label: {
                    Label("Open in New Window", systemImage: "macwindow.badge.plus")
                }
                Divider()
            }
            ListToggleMenuButton(splitPane: environment.splitPane)
            Divider()
            Button(action: environment.importLibrary) {
                Label("Import Library…", systemImage: "square.and.arrow.down")
            }
            Button(action: environment.exportLibrary) {
                Label("Export Library…", systemImage: "square.and.arrow.up")
            }
            Divider()
            Button(action: environment.newFolder) {
                Label("New Folder", systemImage: "folder.badge.plus")
            }
            Button(action: environment.addFolder) {
                Label("Add Folder…", systemImage: "plus.rectangle.on.folder")
            }
            Button(action: environment.switchWorkspace) {
                Label("Switch Workspace", systemImage: "arrow.left.arrow.right")
            }
            if updates.repository != nil {
                Divider()
                Button {
                    onShowUpdateSettings()
                    Task { await updates.checkManually() }
                } label: {
                    Label("Check for Updates…", systemImage: "arrow.triangle.2.circlepath")
                }
                .disabled(updates.isBusy)
            }
        } label: {
            Label("More", systemImage: "ellipsis")
        }
        .menuIndicator(.hidden)
        .badge(hasUpdateAvailable ? 1 : 0)
        .help("More Actions")
    }
}

struct LibraryToolbarButton: View {
    @ObservedObject var session: DocumentSession

    var body: some View {
        Button {
            session.toggleLibrary()
        } label: {
            Label("Library", systemImage: "books.vertical")
                .foregroundStyle(session.libraryOpen ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
        }
        .help("Toggle Library")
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
        Button {
            splitPane.toggleListCollapsed()
        } label: {
            Label(
                splitPane.listCollapsed ? "Show Excalidraw List" : "Hide Excalidraw List",
                systemImage: "sidebar.left"
            )
        }
    }
}
