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
        ScrollViewReader { proxy in
            folderList
                .onAppear {
                    scrollToSelected(proxy: proxy)
                }
                .onChange(of: workspace.selectedFolder) { _, _ in
                    scrollToSelected(proxy: proxy)
                }
                .onChange(of: workspace.roots) { _, _ in
                    scrollToSelected(proxy: proxy)
                }
        }
    }

    private var folderList: some View {
        List(selection: folderSelection) {
            ForEach(workspace.roots) { root in
                if workspace.roots.count > 1 {
                    Section(root.name) {
                        FolderTree(
                            nodes: root.children,
                            environment: environment,
                            workspace: workspace
                        )
                    }
                } else {
                    FolderTree(
                        nodes: root.children,
                        environment: environment,
                        workspace: workspace
                    )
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
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Settings…")
                .help("Settings…")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .toolbar {
            SidebarAddFolderToolbar(splitPane: environment.splitPane, action: environment.addFolder)
        }
    }

    private func scrollToSelected(proxy: ScrollViewProxy) {
        guard let folder = workspace.selectedFolder else { return }
        let target = FolderReveal.canonical(folder).path
        DispatchQueue.main.async {
            proxy.scrollTo(target, anchor: .center)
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

private struct FolderTree: View {
    let nodes: [FolderNode]
    @ObservedObject var environment: AppEnvironment
    @ObservedObject var workspace: WorkspaceStore

    var body: some View {
        ForEach(nodes) { node in
            if node.children.isEmpty {
                folderLabel(node)
            } else {
                DisclosureGroup(isExpanded: expandedBinding(node.url)) {
                    FolderTree(
                        nodes: node.children,
                        environment: environment,
                        workspace: workspace
                    )
                } label: {
                    folderLabel(node)
                }
                .tag(node.url)
            }
        }
    }

    private func folderLabel(_ node: FolderNode) -> some View {
        FolderRow(node: node, environment: environment, workspace: workspace)
            .id(node.url.path)
    }

    private func expandedBinding(_ url: URL) -> Binding<Bool> {
        Binding(
            get: { workspace.expandedFolders.contains(url.path) },
            set: { isOpen in
                workspace.setFolderExpanded(url, isOpen)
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
