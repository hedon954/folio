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
                    scrollToRenaming(proxy: proxy)
                }
                .onChange(of: environment.renaming) { _, _ in
                    scrollToRenaming(proxy: proxy)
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
                Button {
                    environment.newFolder(in: root)
                } label: {
                    Label("New Folder", systemImage: "folder.badge.plus")
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                Button(action: environment.newCanvas) {
                    Label("New Excalidraw", systemImage: "square.and.pencil")
                }
                .keyboardShortcut("n", modifiers: .command)
                Divider()
            }
            Button(action: environment.switchWorkspace) {
                Label("Switch Workspace", systemImage: "arrow.left.arrow.right")
            }
            Button(action: environment.addFolder) {
                Label("Add Folder…", systemImage: "plus.rectangle.on.folder")
            }
            .keyboardShortcut("o", modifiers: [.command, .shift])
            if let root = environment.rootForBlankMenu() {
                Button {
                    workspace.reveal(root)
                } label: {
                    Label("Show in Finder", systemImage: "folder")
                }
            }
            Divider()
            Button {
                workspace.refresh()
            } label: {
                Label("Refresh Workspace", systemImage: "arrow.clockwise")
            }
            Button(action: onOpenSettings) {
                Label("Settings…", systemImage: "gearshape")
            }
            .keyboardShortcut(",", modifiers: .command)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SidebarFooterBar(scanning: workspace.scanning, onOpenSettings: onOpenSettings)
        }
    }

    private func scrollToSelected(proxy: ScrollViewProxy) {
        guard let folder = workspace.selectedFolder else { return }
        scroll(FolderReveal.canonical(folder).path, proxy: proxy)
    }

    private func scrollToRenaming(proxy: ScrollViewProxy) {
        guard let renaming = environment.renaming else { return }
        scroll(FolderReveal.canonical(renaming).path, proxy: proxy)
    }

    private func scroll(_ path: String, proxy: ScrollViewProxy) {
        DispatchQueue.main.async {
            proxy.scrollTo(path, anchor: .center)
        }
    }

    private var folderSelection: Binding<URL?> {
        Binding(
            get: {
                guard let selected = workspace.selectedFolder else { return nil }
                return environment.isRenaming(selected) ? nil : selected
            },
            set: { next in
                if next == nil, let selected = workspace.selectedFolder, environment.isRenaming(selected) {
                    return
                }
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
        Group {
            if environment.isRenaming(node.url) {
                Label {
                    StemField(
                        text: $environment.renameText,
                        selectedRange: $environment.renameRange,
                        style: .sidebar,
                        onCommit: { environment.commitRename() },
                        onCancel: { environment.cancelRename() }
                    )
                    .fixedSize(horizontal: true, vertical: false)
                } icon: {
                    Image(systemName: "folder")
                }
            } else {
                Label(node.name, systemImage: "folder")
                    .lineLimit(1)
                    .help(node.name)
            }
        }
        .badge(workspace.canvases(in: node.url).count)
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
        Button {
            make(in: url, canvas: true)
        } label: {
            Label("New Excalidraw", systemImage: "square.and.pencil")
        }
        Button {
            make(in: url, canvas: false)
        } label: {
            Label("New Folder", systemImage: "folder.badge.plus")
        }
        Divider()
        if !workspace.isRoot(url) {
            Button {
                environment.beginRename(url)
            } label: {
                Label("Rename", systemImage: "pencil")
            }
            Button(role: .destructive) {
                environment.confirmTrash(url)
            } label: {
                Label("Move to Trash", systemImage: "trash")
            }
        }
        Button {
            workspace.reveal(url)
        } label: {
            Label("Show in Finder", systemImage: "folder")
        }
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

private struct SidebarFooterBar: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var hoveredSettings = false
    let scanning: Bool
    let onOpenSettings: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            if scanning {
                ProgressView()
                    .controlSize(.mini)
                Text("Scanning…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button(action: onOpenSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 15, weight: .regular))
                    .foregroundStyle(Color.primary.opacity(hoveredSettings ? 0.92 : 0.72))
                    .frame(width: 32, height: 32)
                    .background {
                        if hoveredSettings {
                            Circle().fill(FolioChrome.hoverWash(colorScheme))
                        }
                    }
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .onHover { hoveredSettings = $0 }
            .accessibilityLabel("Settings…")
            .help("Settings…")
        }
        .frame(height: 36)
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
    }
}
