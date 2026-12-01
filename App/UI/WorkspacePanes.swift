import AppKit
import SwiftUI

struct SidebarPane: View {
    @ObservedObject var environment: AppEnvironment
    @ObservedObject var workspace: WorkspaceStore

    init(environment: AppEnvironment) {
        self.environment = environment
        workspace = environment.workspace
    }

    var body: some View {
        List(selection: folderSelection) {
            OutlineGroup(workspace.roots, children: \.outlineChildren) { node in
                FolderRow(node: node, environment: environment, workspace: workspace)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            if workspace.scanning {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.mini)
                    Text("Scanning…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
        }
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button(action: environment.addFolder) {
                    Label("Add Folder", systemImage: "folder.badge.plus")
                }
                .help("Add Folder…")
            }
        }
    }

    private var folderSelection: Binding<URL?> {
        Binding(
            get: { workspace.selectedFolder },
            set: { workspace.selectedFolder = $0 }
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
        Button("New Canvas") { make(in: url, canvas: true) }
        Button("New Folder") { make(in: url, canvas: false) }
        Divider()
        if !workspace.isRoot(url) {
            Button("Rename") { environment.beginRename(url) }
            Button("Move to Trash") { environment.confirmTrash(url) }
        } else {
            Button("Remove from Workspace") { workspace.removeRoot(url) }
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
                emptyState(searching ? "No Matching Canvases" : "No Canvases")
            } else {
                ScrollView {
                    notes
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(FolioPalette.pageSurface(colorScheme))
        .navigationTitle(searching ? "Search Results" : (workspace.selectedFolder?.lastPathComponent ?? "Folio"))
        .navigationSubtitle(subtitleText)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("New Canvas", action: environment.newCanvas)
                    Button("New Folder", action: environment.newFolder)
                    Divider()
                    Button("Add Folder…", action: environment.addFolder)
                } label: {
                    Label("More", systemImage: "ellipsis")
                }
                .menuIndicator(.hidden)
                .help("Folder Actions")
            }
        }
    }

    private var searching: Bool {
        !environment.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var subtitleText: String {
        if searching {
            return "\(files.count) \(files.count == 1 ? "result" : "results")"
        }
        guard workspace.selectedFolder != nil else { return "No Folder" }
        return "\(files.count) \(files.count == 1 ? "canvas" : "canvases")"
    }

    private var notes: some View {
        LazyVStack(alignment: .leading, spacing: 4) {
            ForEach(files) { file in
                noteCard(file)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private func emptyState(_ text: String) -> some View {
        VStack(spacing: 8) {
            Spacer()
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if workspace.selectedFolder != nil, !searching {
                Button("New Canvas", action: environment.newCanvas)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private func noteCard(_ file: CanvasFile) -> some View {
        let openPath = documents.activeMainTab
            .flatMap { documents.session($0)?.url.standardizedFileURL.resolvingSymlinksInPath().path }
        let selected = openPath == file.url.standardizedFileURL.resolvingSymlinksInPath().path
        return Group {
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
        .padding(.horizontal, 10)
        .contextMenu {
            Button("Open in New Tab") { _ = documents.open(url: file.url, placement: .newTab) }
            Button("Open in New Window") { _ = documents.open(url: file.url, placement: .newWindow) }
            Divider()
            Button("Rename") { environment.beginRename(file.url) }
            Button("Move to Trash") { environment.confirmTrash(file.url) }
            Button("Show in Finder") { workspace.reveal(file.url) }
        }
        .onDrag { NSItemProvider(object: file.url as NSURL) }
        .onAppear { thumbnails.request(file.url) }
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
