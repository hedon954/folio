import AppKit
import SwiftUI

struct CanvasBrowser: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expandedReferences: Set<String> = []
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
        ScrollViewReader { proxy in
            fileList
                .onAppear { scrollRenamingFile(into: proxy) }
                .onChange(of: environment.renaming) { _, _ in
                    scrollRenamingFile(into: proxy)
                }
                .onChange(of: files.map(\.id)) { _, _ in
                    scrollRenamingFile(into: proxy)
                }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack {
                Spacer(minLength: 0)
                Text(subtitleText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(height: 36)
            .padding(.horizontal, 12)
            .padding(.bottom, 16)
        }
        .contextMenu { blankAreaMenu }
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

    @ViewBuilder
    private var fileList: some View {
        if workspace.selectedFolder == nil, !searching {
            emptyState("No Folder Selected", symbol: "folder")
        } else if files.isEmpty {
            emptyState(
                LocalizedStringKey(searching ? "No Matching Excalidraw Files" : "No Excalidraw Files"),
                symbol: searching ? "magnifyingglass" : "scribble.variable"
            )
        } else {
            ScrollView {
                notes
            }
            .softScrollEdges()
        }
    }

    private func scrollRenamingFile(into proxy: ScrollViewProxy) {
        guard let renaming = environment.renaming else { return }
        let path = FolderReveal.canonical(renaming).path
        guard files.contains(where: { FolderReveal.canonical($0.url).path == path }) else { return }
        DispatchQueue.main.async {
            proxy.scrollTo(path, anchor: .center)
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
        return LazyVStack(alignment: .leading, spacing: 5) {
            ForEach(files) { file in
                CanvasFileCardRow(
                    file: file,
                    selected: openPath == file.url.standardizedFileURL.path,
                    searching: searching,
                    expanded: expandedReferences.contains(file.url.path),
                    onToggleReferences: { toggleReferences(for: file.url.path) },
                    environment: environment,
                    workspace: workspace,
                    documents: documents,
                    thumbnails: thumbnails
                )
                .id(file.url.path)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 12)
        .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: files.map(\.id))
    }

    private func toggleReferences(for path: String) {
        withAnimation(.snappy(duration: 0.2)) {
            if expandedReferences.contains(path) {
                expandedReferences.remove(path)
            } else {
                expandedReferences.insert(path)
            }
        }
    }

    private func emptyState(_ text: LocalizedStringKey, symbol: String) -> some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: symbol)
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if workspace.selectedFolder != nil, !searching {
                Button(action: environment.newCanvas) {
                    Label("New Excalidraw", systemImage: "square.and.pencil")
                }
                .glassButton()
                .controlSize(.small)
                .padding(.top, 2)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .contextMenu { blankAreaMenu }
    }

    @ViewBuilder
    private var blankAreaMenu: some View {
        Button(action: environment.newCanvas) {
            Label("New Excalidraw", systemImage: "square.and.pencil")
        }
        .keyboardShortcut("n", modifiers: .command)
        .disabled(workspace.selectedFolder == nil)
        Button(action: environment.newFolder) {
            Label("New Folder", systemImage: "folder.badge.plus")
        }
        .keyboardShortcut("n", modifiers: [.command, .shift])
        .disabled(workspace.selectedFolder == nil)
        Divider()
        Button(action: environment.toggleSearch) {
            Label("Search Workspace", systemImage: "magnifyingglass")
        }
        .keyboardShortcut("f", modifiers: .command)
        if let folder = workspace.selectedFolder {
            Button {
                workspace.reveal(folder)
            } label: {
                Label("Show in Finder", systemImage: "folder")
            }
        }
        Divider()
        Button {
            environment.setListCollapsed(true)
        } label: {
            Label("Hide Excalidraw List", systemImage: "sidebar.left")
        }
        .keyboardShortcut("l", modifiers: [.command, .option])
        Button {
            workspace.refresh()
        } label: {
            Label("Refresh Workspace", systemImage: "arrow.clockwise")
        }
    }
}

private struct CanvasFileCardRow: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false
    @State private var isDragging = false
    let file: CanvasFile
    let selected: Bool
    let searching: Bool
    let expanded: Bool
    let onToggleReferences: () -> Void
    @ObservedObject var environment: AppEnvironment
    @ObservedObject var workspace: WorkspaceStore
    @ObservedObject var documents: DocumentCoordinator
    @ObservedObject var thumbnails: ExcalidrawThumbnailer

    var body: some View {
        let references = environment.references.items(for: file.url)
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 3) {
                if !references.isEmpty {
                    Button(action: onToggleReferences) {
                        Image(systemName: expanded ? "chevron.down" : "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 20, height: 20)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(LocalizedStringKey(expanded ? "Hide References" : "Show References"))
                }
                if environment.isRenaming(file.url) {
                    cardContent
                } else {
                    Button {
                        let commandHeld = NSApp.currentEvent?.modifierFlags.contains(.command) == true
                        _ = documents.open(url: file.url, placement: commandHeld ? .newTab : .current)
                    } label: {
                        cardContent
                    }
                    .buttonStyle(.plain)
                    .opacity(isDragging ? 0.45 : 1)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isDragging)
                    .overlay {
                        FileCardDragSource(spec: FileCardDragSpec(
                            url: file.url,
                            title: file.name,
                            subtitle: cardSubtitle,
                            thumbnail: thumbnails.image(for: file.url),
                            selected: selected,
                            onOpen: { commandHeld in
                                _ = documents.open(url: file.url, placement: commandHeld ? .newTab : .current)
                            },
                            onDragStateChange: { dragging in
                                isDragging = dragging
                            }
                        ))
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
        .onHover { isHovered = $0 }
        .contextMenu { fileMenu }
        .onAppear { thumbnails.request(file.url) }
    }

    @ViewBuilder
    private var fileMenu: some View {
        Button {
            _ = documents.open(url: file.url, placement: .newTab)
        } label: {
            Label("Open in New Tab", systemImage: "plus.square.on.square")
        }
        Button {
            _ = documents.open(url: file.url, placement: .newWindow)
        } label: {
            Label("Open in New Window", systemImage: "macwindow.badge.plus")
        }
        Divider()
        Button {
            environment.beginRename(file.url)
        } label: {
            Label("Rename", systemImage: "pencil")
        }
        Button(role: .destructive) {
            environment.confirmTrash(file.url)
        } label: {
            Label("Move to Trash", systemImage: "trash")
        }
        Button {
            workspace.reveal(file.url)
        } label: {
            Label("Show in Finder", systemImage: "folder")
        }
        Divider()
        Button {
            environment.addReference(from: file.url)
        } label: {
            Label("Add Reference…", systemImage: "link.badge.plus")
        }
    }

    private var cardContent: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return HStack(alignment: .center, spacing: 11) {
            thumbnail
            VStack(alignment: .leading, spacing: 3) {
                titleLabel
                    .font(.subheadline.weight(selected ? .semibold : .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(cardSubtitle)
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
        .background {
            if selected {
                shape
                    .fill(FolioChrome.openWash(colorScheme))
                    .overlay {
                        shape.strokeBorder(FolioChrome.openStroke(colorScheme), lineWidth: 0.75)
                    }
            } else if isHovered {
                shape.fill(FolioChrome.hoverWash(colorScheme))
            }
        }
        .contentShape(shape)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var cardSubtitle: String {
        if searching {
            return file.url.deletingLastPathComponent().lastPathComponent
        }
        if let modified = file.modified {
            return modified.formatted(date: .abbreviated, time: .shortened)
        }
        return file.url.deletingLastPathComponent().lastPathComponent
    }

    @ViewBuilder
    private var titleLabel: some View {
        if environment.isRenaming(file.url) {
            StemField(
                text: $environment.renameText,
                selectedRange: $environment.renameRange,
                style: .card,
                onCommit: { environment.commitRename() },
                onCancel: { environment.cancelRename() }
            )
        } else {
            Text(file.name)
                .lineLimit(1)
                .help(file.name)
        }
    }

    private var thumbnail: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        return ZStack {
            shape.fill(colorScheme == .dark ? Color.white.opacity(0.06) : Color.white)
            if let image = thumbnails.image(for: file.url) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(3)
            } else {
                Image(systemName: "scribble.variable")
                    .font(.system(size: 12))
                    .foregroundStyle(.quaternary)
            }
        }
        .frame(width: 54, height: 39)
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(
                Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.09),
                lineWidth: 0.75
            )
        )
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.22 : 0.05), radius: 2, y: 1)
        .accessibilityHidden(true)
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
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture {
            guard !item.missing else { return }
            _ = documents.open(url: item.url, placement: .current)
        }
        .contextMenu {
            if !item.missing {
                Button {
                    _ = documents.open(url: item.url, placement: .current)
                } label: {
                    Label("Open", systemImage: "arrow.up.forward.square")
                }
            }
            Button(role: .destructive) {
                environment.removeReference(owner: item.owner, target: item.linkedURL)
            } label: {
                Label("Remove Reference", systemImage: "trash")
            }
            if item.direction == .outgoing {
                Button {
                    environment.retargetReference(owner: item.owner, target: item.linkedURL)
                } label: {
                    Label("Choose Another File…", systemImage: "arrow.triangle.2.circlepath")
                }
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
                    Button(action: onNewCanvas) {
                        Label("New Excalidraw", systemImage: "square.and.pencil")
                    }
                    Button(action: onNewFolder) {
                        Label("New Folder", systemImage: "folder.badge.plus")
                    }
                    Divider()
                    Button(action: onAddFolder) {
                        Label("Add Folder…", systemImage: "plus.rectangle.on.folder")
                    }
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
