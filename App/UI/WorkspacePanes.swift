import AppKit
import SwiftUI

struct SidebarPane: View {
    @ObservedObject var environment: AppEnvironment

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Folio").font(.headline)
                Spacer()
                Button {
                    environment.sidebarCollapsed = true
                } label: {
                    Image(systemName: "sidebar.leading")
                }
                .buttonStyle(.borderless)
                .help("Collapse sidebar")
            }
            .padding(8)
            List(selection: Binding(
                get: { environment.workspace.selectedFolder },
                set: { environment.workspace.selectedFolder = $0 }
            )) {
                ForEach(environment.workspace.roots) { node in
                    FolderRows(node: node, environment: environment)
                }
            }
            .contextMenu {
                Button("Add Folder…") { environment.addFolder() }
            }
            HStack {
                if environment.workspace.scanning {
                    ProgressView().controlSize(.small)
                }
                Text(environment.workspace.scanning ? "Scanning…" : "\(environment.workspace.rootURLs.count) folders")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(8)
        }
    }
}

struct FolderRows: View {
    let node: FolderNode
    @ObservedObject var environment: AppEnvironment

    var body: some View {
        if node.children.isEmpty {
            row
        } else {
            DisclosureGroup {
                ForEach(node.children) { child in
                    FolderRows(node: child, environment: environment)
                }
            } label: {
                row
            }
        }
    }

    private var row: some View {
        Text(node.name)
            .tag(node.url)
            .onTapGesture { environment.workspace.selectedFolder = node.url }
            .contextMenu { folderMenu(node.url) }
            .dropDestination(for: URL.self) { urls, _ in
                for url in urls {
                    Task { try? await environment.workspace.move(url, into: node.url) }
                }
                return true
            }
    }

    @ViewBuilder
    private func folderMenu(_ url: URL) -> some View {
        Button("New Folder") { Task { await make(in: url, canvas: false) } }
        Button("New Canvas") { Task { await make(in: url, canvas: true) } }
        if !environment.workspace.isRoot(url) {
            Button("Rename") { environment.beginRename(url) }
            Button("Move to Trash") { environment.confirmTrash(url) }
        } else {
            Button("Remove from Workspace") { environment.workspace.removeRoot(url) }
        }
        Button("Show in Finder") { environment.workspace.reveal(url) }
    }

    private func make(in folder: URL, canvas: Bool) async {
        environment.workspace.selectedFolder = folder
        if canvas {
            environment.newCanvas()
        } else {
            environment.newFolder()
        }
    }
}

struct CanvasBrowser: View {
    @ObservedObject var environment: AppEnvironment
    let files: [CanvasFile]
    var showsGrid: Bool

    var body: some View {
        VStack(spacing: 0) {
            if showsGrid {
                grid
            } else {
                list
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .contextMenu {
            Button("New Canvas") { environment.newCanvas() }
        }
        .onTapGesture { environment.renaming = nil }
    }

    private var grid: some View {
        ScrollView {
            if files.isEmpty {
                empty
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 180, maximum: 240), spacing: 16)], spacing: 16) {
                    ForEach(files) { file in
                        fileCell(file, large: true)
                    }
                }
                .padding(16)
            }
        }
    }

    private var list: some View {
        List(files) { file in
            fileCell(file, large: false)
        }
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Text("This folder is empty")
            Button("New Canvas") { environment.newCanvas() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }

    private func fileCell(_ file: CanvasFile, large: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            thumbnail(file, large: large)
            name(file)
            if let modified = file.modified {
                Text(modified.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { _ = environment.documents.open(url: file.url, placement: .current) }
        .simultaneousGesture(TapGesture().onEnded {
            if NSApp.currentEvent?.modifierFlags.contains(.command) == true {
                _ = environment.documents.open(url: file.url, placement: .newTab)
            }
        })
        .contextMenu {
            Button("Open in New Tab") { _ = environment.documents.open(url: file.url, placement: .newTab) }
            Button("Open in New Window") { _ = environment.documents.open(url: file.url, placement: .newWindow) }
            Button("Rename") { environment.beginRename(file.url) }
            Button("Move to Trash") { environment.confirmTrash(file.url) }
            Button("Show in Finder") { environment.workspace.reveal(file.url) }
        }
        .onDrag { NSItemProvider(object: file.url as NSURL) }
        .onAppear { environment.thumbnails.request(file.url) }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func name(_ file: CanvasFile) -> some View {
        if environment.renaming == file.url {
            StemField(
                text: $environment.renameText,
                stemLength: file.name.count,
                onCommit: { environment.commitRename() },
                onCancel: { environment.renaming = nil }
            )
        } else {
            Text(file.name)
                .lineLimit(2)
                .onTapGesture { environment.beginRename(file.url) }
        }
    }

    @ViewBuilder
    private func thumbnail(_ file: CanvasFile, large: Bool) -> some View {
        let side: CGFloat = large ? 180 : 44
        ZStack {
            RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .controlBackgroundColor))
            if let image = environment.thumbnails.image(for: file.url) {
                Image(nsImage: image).resizable().scaledToFit().padding(4)
            } else {
                Image(systemName: "square.and.pencil").foregroundStyle(.secondary)
            }
        }
        .frame(width: large ? nil : side, height: side)
        .accessibilityHidden(true)
    }
}
