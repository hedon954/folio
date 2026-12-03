import AppKit
import SwiftUI

struct SidebarPane: View {
    @ObservedObject var environment: AppEnvironment
    @ObservedObject var workspace: WorkspaceStore
    let onOpenSettings: () -> Void

    init(environment: AppEnvironment, onOpenSettings: @escaping () -> Void = {}) {
        self.environment = environment
        workspace = environment.workspace
        self.onOpenSettings = onOpenSettings
    }

    var body: some View {
        List(selection: folderSelection) {
            ForEach(workspace.roots) { root in
                if workspace.roots.count > 1 {
                    Section(root.name) {
                        folderTree(root.children)
                    }
                } else {
                    folderTree(root.children)
                }
            }
        }
        .listStyle(.sidebar)
        .contextMenu {
            if let root = environment.rootForBlankMenu() {
                Button("New Folder") { environment.newFolder(in: root) }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack(spacing: 6) {
                if workspace.scanning {
                    ProgressView()
                        .controlSize(.mini)
                    Text("Scanning…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape")
                        .imageScale(.medium)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Settings…")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .toolbar {
            SidebarAddFolderToolbar(splitPane: environment.splitPane, action: environment.addFolder)
        }
    }

    private func folderTree(_ nodes: [FolderNode]) -> some View {
        OutlineGroup(nodes, children: \.outlineChildren) { node in
            FolderRow(node: node, environment: environment, workspace: workspace)
        }
    }

    private var folderSelection: Binding<URL?> {
        Binding(
            get: { workspace.selectedFolder },
            set: { next in
                guard workspace.selectedFolder != next else { return }
                DispatchQueue.main.async {
                    workspace.selectedFolder = next
                }
            }
        )
    }
}

struct FolderRow: View {
    let node: FolderNode
    @ObservedObject var environment: AppEnvironment
    @ObservedObject var workspace: WorkspaceStore

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "folder")
                .foregroundStyle(.secondary)
            if environment.isRenaming(node.url) {
                StemField(
                    text: $environment.renameText,
                    stemLength: node.name.count,
                    onCommit: { environment.commitRename() },
                    onCancel: { environment.cancelRename() }
                )
            } else {
                Text(node.name)
                    .lineLimit(1)
                    .help(node.name)
            }
            Spacer(minLength: 8)
            Text("\(workspace.canvases(in: node.url).count)")
                .font(.callout)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .tag(node.url)
        .contextMenu { folderMenu(node.url) }
        .dropDestination(for: URL.self) { urls, _ in
            for url in urls {
                Task { try? await workspace.move(url, into: node.url) }
            }
            return true
        }
    }

    @ViewBuilder
    private func folderMenu(_ url: URL) -> some View {
        Button("New Excalidraw") { make(in: url, canvas: true) }
        Button("New Folder") { make(in: url, canvas: false) }
        Divider()
        if !workspace.isRoot(url) {
            Button("Rename") { environment.beginRename(url) }
            Button("Move to Trash") { environment.confirmTrash(url) }
        }
        Button("Show in Finder") { workspace.reveal(url) }
    }

    private func make(in folder: URL, canvas: Bool) {
        workspace.selectedFolder = folder
        if canvas {
            environment.newCanvas()
        } else {
            environment.newFolder()
        }
    }
}

struct CanvasBrowser: View {
    @State private var expandedReferences: Set<String> = []
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var environment: AppEnvironment
    @ObservedObject var workspace: WorkspaceStore
    @ObservedObject var documents: DocumentCoordinator
    @ObservedObject var thumbnails: ExcalidrawThumbnailer
    let files: [CanvasFile]

    init(environment: AppEnvironment, files: [CanvasFile]) {
        self.environment = environment
        workspace = environment.workspace
        documents = environment.documents
        thumbnails = environment.thumbnails
        self.files = files
    }

    var body: some View {
        Group {
            if workspace.selectedFolder == nil, !searching {
                emptyState("No Folder Selected")
            } else if files.isEmpty {
                emptyState(LocalizedStringKey(searching ? "No Matching Excalidraw Files" : "No Excalidraw Files"))
            } else {
                ScrollView {
                    notes
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(FolioPalette.pageSurface(colorScheme).ignoresSafeArea(edges: .top))
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Color(nsColor: .separatorColor))
                .frame(width: 1)
                .ignoresSafeArea(edges: .top)
        }
        .hideWindowToolbarBackground()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack {
                Spacer(minLength: 0)
                Text(subtitleText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .contextMenu {
            if workspace.selectedFolder != nil {
                Button("New Excalidraw", action: environment.newCanvas)
            }
        }
        .navigationTitle(searching ? String(localized: "Search Results") : (workspace.selectedFolder?.lastPathComponent ?? "Folio"))
        .toolbar {
            CanvasBrowserToolbar(
                splitPane: environment.splitPane,
                onNewCanvas: environment.newCanvas,
                onNewFolder: environment.newFolder,
                onAddFolder: environment.addFolder,
                onHideList: { environment.setListCollapsed(true) }
            )
        }
    }

    private var searching: Bool {
        !environment.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var subtitleText: String {
        if searching {
            return files.count == 1
                ? String(localized: "1 result")
                : String(localized: "\(files.count) results")
        }
        guard workspace.selectedFolder != nil else { return String(localized: "No Folder") }
        return files.count == 1
            ? String(localized: "1 Excalidraw file")
            : String(localized: "\(files.count) Excalidraw files")
    }

    private var notes: some View {
        let openPath = documents.activeMainTab
            .flatMap { documents.session($0)?.url.standardizedFileURL.path }
        return LazyVStack(alignment: .leading, spacing: 4) {
            ForEach(files) { file in
                noteCard(file, openPath: openPath)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private func emptyState(_ text: LocalizedStringKey) -> some View {
        VStack(spacing: 8) {
            Spacer()
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if workspace.selectedFolder != nil, !searching {
                Button("New Excalidraw", action: environment.newCanvas)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .contextMenu {
            Button("New Excalidraw", action: environment.newCanvas)
                .disabled(workspace.selectedFolder == nil)
        }
    }

    private func noteCard(_ file: CanvasFile, openPath: String?) -> some View {
        let selected = openPath == file.url.standardizedFileURL.path
        let references = environment.references.items(for: file.url)
        let expanded = expandedReferences.contains(file.url.path)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 2) {
                if !references.isEmpty {
                    Button {
                        if expanded {
                            expandedReferences.remove(file.url.path)
                        } else {
                            expandedReferences.insert(file.url.path)
                        }
                    } label: {
                        Image(systemName: expanded ? "chevron.down" : "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 14, height: 14)
                    }
                    .buttonStyle(.plain)
                    .help(LocalizedStringKey(expanded ? "Hide References" : "Show References"))
                }
                Group {
                    if environment.isRenaming(file.url) {
                        cardContent(file, selected: selected)
                    } else {
                        Button {
                            let commandHeld = NSApp.currentEvent?.modifierFlags.contains(.command) == true
                            _ = documents.open(url: file.url, placement: commandHeld ? .newTab : .current)
                        } label: {
                            cardContent(file, selected: selected)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if expanded {
                ForEach(references) { item in
                    referenceRow(item)
                }
            }
        }
        .padding(.horizontal, 10)
        .contextMenu {
            Button("Open in New Tab") { _ = documents.open(url: file.url, placement: .newTab) }
            Button("Open in New Window") { _ = documents.open(url: file.url, placement: .newWindow) }
            Divider()
            Button("Rename") { environment.beginRename(file.url) }
            Button("Move to Trash") { environment.confirmTrash(file.url) }
            Button("Show in Finder") { workspace.reveal(file.url) }
            Divider()
            Button("Add Reference…") { environment.addReference(from: file.url) }
        }
        .onDrag { NSItemProvider(object: file.url as NSURL) }
        .onAppear { thumbnails.request(file.url) }
    }

    private func referenceRow(_ item: ExcalidrawReferences.Item) -> some View {
        let symbol = item.missing
            ? "exclamationmark.triangle"
            : (item.direction == .incoming ? "arrow.turn.up.left" : "arrow.turn.down.right")
        return HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.caption2)
                .foregroundStyle(item.missing ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
            Text(item.name)
                .font(.callout)
                .lineLimit(1)
                .help(item.name)
            if item.missing {
                Text("Unavailable")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if item.direction == .incoming {
                Text("Referenced by")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 28)
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .onTapGesture {
            guard !item.missing else { return }
            _ = documents.open(url: item.url, placement: .current)
        }
        .contextMenu {
            if !item.missing {
                Button("Open") { _ = documents.open(url: item.url, placement: .current) }
            }
            Button("Remove Reference") { environment.removeReference(owner: item.owner, target: item.linkedURL) }
            if item.direction == .outgoing {
                Button("Choose Another File…") { environment.retargetReference(owner: item.owner, target: item.linkedURL) }
            }
        }
    }

    private func cardContent(_ file: CanvasFile, selected: Bool) -> some View {
        HStack(alignment: .center, spacing: 10) {
            thumbnail(file)
            VStack(alignment: .leading, spacing: 3) {
                name(file)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(selected ? Color.accentColor : Color.primary)
                    .lineLimit(1)
                Text(cardSubtitle(for: file))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
        }
        .padding(.leading, 8)
        .padding(.trailing, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            selected ? FolioPalette.selectionFill(colorScheme) : Color.clear,
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(selected ? FolioPalette.selectionStroke(colorScheme) : Color.clear)
        )
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func cardSubtitle(for file: CanvasFile) -> String {
        if searching {
            return file.url.deletingLastPathComponent().lastPathComponent
        }
        if let modified = file.modified {
            return modified.formatted(date: .abbreviated, time: .shortened)
        }
        return file.url.deletingLastPathComponent().lastPathComponent
    }

    @ViewBuilder
    private func name(_ file: CanvasFile) -> some View {
        if environment.isRenaming(file.url) {
            StemField(
                text: $environment.renameText,
                stemLength: file.name.count,
                onCommit: { environment.commitRename() },
                onCancel: { environment.cancelRename() }
            )
        } else {
            Text(file.name)
                .lineLimit(1)
                .help(file.name)
        }
    }

    private func thumbnail(_ file: CanvasFile) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(FolioPalette.chromePillSurface(colorScheme))
            if let image = thumbnails.image(for: file.url) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(2)
            } else {
                Image(systemName: "scribble.variable")
                    .font(.system(size: 11))
                    .foregroundStyle(.quaternary)
            }
        }
        .frame(width: 48, height: 36)
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(FolioPalette.chromeBorder(colorScheme))
        )
        .accessibilityHidden(true)
    }
}

private struct SidebarAddFolderToolbar: ToolbarContent {
    @ObservedObject var splitPane: SplitPaneState
    let action: () -> Void

    var body: some ToolbarContent {
        if !splitPane.sidebarCollapsed {
            if #available(macOS 26.0, *) {
                ToolbarSpacer(.flexible)
            }
            ToolbarItem(placement: .automatic) {
                Button(action: action) {
                    Label("Add Folder", systemImage: "folder.badge.plus")
                        .offset(x: 10)
                }
                .help("Add Folder…")
            }
        }
    }
}

private struct CanvasBrowserToolbar: ToolbarContent {
    @ObservedObject var splitPane: SplitPaneState
    let onNewCanvas: () -> Void
    let onNewFolder: () -> Void
    let onAddFolder: () -> Void
    let onHideList: () -> Void

    var body: some ToolbarContent {
        if !splitPane.listCollapsed {
            ToolbarItemGroup(placement: .primaryAction) {
                Menu {
                    Button("New Excalidraw", action: onNewCanvas)
                    Button("New Folder", action: onNewFolder)
                    Divider()
                    Button("Add Folder…", action: onAddFolder)
                } label: {
                    Label("New", systemImage: "plus")
                }
                .menuIndicator(.hidden)
                .help("New")
                Button(action: onHideList) {
                    Label("Hide Excalidraw List", systemImage: "sidebar.left")
                }
                .help("Hide Excalidraw List")
            }
        }
    }
}
