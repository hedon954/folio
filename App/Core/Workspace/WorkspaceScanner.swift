import Foundation

struct FolderNode: Identifiable, Hashable, Sendable {
    var id: String {
        url.path
    }

    let url: URL
    let name: String
    let children: [FolderNode]
    var outlineChildren: [FolderNode]? {
        children.isEmpty ? nil : children
    }
}

struct CanvasFile: Identifiable, Hashable, Sendable {
    var id: String {
        url.path
    }

    let url: URL
    let name: String
    let modified: Date?
}

enum WorkspaceScanner {
    struct Snapshot: Sendable {
        let trees: [FolderNode]
        let canvasesByFolder: [String: [CanvasFile]]
    }

    static func snapshot(roots: [URL]) -> Snapshot {
        var canvasesByFolder: [String: [CanvasFile]] = [:]
        let trees = roots.map { scanTree(in: $0, canvasesByFolder: &canvasesByFolder) }
        return Snapshot(trees: trees, canvasesByFolder: canvasesByFolder)
    }

    static func folderTree(root: URL) -> FolderNode {
        FolderNode(url: root, name: root.lastPathComponent, children: childFolders(in: root))
    }

    static func canvases(in directory: URL) -> [CanvasFile] {
        entries(in: directory).compactMap { url, values in
            guard isCanvas(url, values: values) else { return nil }
            return CanvasFile(url: url, name: url.deletingPathExtension().lastPathComponent, modified: values.contentModificationDate)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func canvasFiles(under roots: [URL]) -> [URL] {
        var files: [URL] = []
        for root in roots {
            files.append(contentsOf: canvases(in: root).map(\.url))
            for folder in childFolders(in: root) {
                files.append(contentsOf: canvasFiles(under: [folder.url]))
            }
        }
        return files
    }

    private static func scanTree(in directory: URL, canvasesByFolder: inout [String: [CanvasFile]]) -> FolderNode {
        let items = entries(in: directory)
        var folders: [FolderNode] = []
        var canvases: [CanvasFile] = []
        for (url, values) in items {
            if values.isDirectory == true, include(url, values: values) {
                folders.append(scanTree(in: url, canvasesByFolder: &canvasesByFolder))
            } else if isCanvas(url, values: values) {
                canvases.append(
                    CanvasFile(
                        url: url,
                        name: url.deletingPathExtension().lastPathComponent,
                        modified: values.contentModificationDate
                    )
                )
            }
        }
        folders.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        canvases.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        canvasesByFolder[directory.standardizedFileURL.path] = canvases
        return FolderNode(url: directory, name: directory.lastPathComponent, children: folders)
    }

    private static func childFolders(in directory: URL) -> [FolderNode] {
        entries(in: directory).compactMap { url, values in
            guard values.isDirectory == true, include(url, values: values) else { return nil }
            return FolderNode(url: url, name: url.lastPathComponent, children: childFolders(in: url))
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static func entries(in directory: URL) -> [(URL, URLResourceValues)] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey, .isHiddenKey, .contentModificationDateKey]
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: keys,
            options: []
        ) else { return [] }
        return items.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { return nil }
            return (url, values)
        }
    }

    private static func include(_ url: URL, values: URLResourceValues) -> Bool {
        if url.lastPathComponent.hasPrefix(".") {
            return false
        }
        if values.isHidden == true || values.isSymbolicLink == true || values.isPackage == true {
            return false
        }
        return true
    }

    private static func isCanvas(_ url: URL, values: URLResourceValues) -> Bool {
        include(url, values: values) && values.isDirectory != true && url.pathExtension.lowercased() == "excalidraw"
    }
}
