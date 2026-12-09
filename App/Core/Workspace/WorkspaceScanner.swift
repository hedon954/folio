import Foundation

enum FolderReveal {
    static func canonical(_ url: URL) -> URL {
        url.standardizedFileURL.resolvingSymlinksInPath()
    }

    /// Folders that must be expanded for `targetPath` to appear in the sidebar.
    /// The workspace root itself is not a row, so it is never included.
    static func ancestorPaths(of targetPath: String, in roots: [FolderNode]) -> [String] {
        var found: [String] = []
        func walk(_ nodes: [FolderNode], trail: [String]) -> Bool {
            for node in nodes {
                if node.url.path == targetPath {
                    found = trail
                    return true
                }
                if walk(node.children, trail: trail + [node.url.path]) {
                    return true
                }
            }
            return false
        }
        for root in roots where walk(root.children, trail: []) {
            return found
        }
        return []
    }

    static func ancestorPaths(of target: URL, under rootURLs: [URL]) -> [String] {
        let targetPath = canonical(target).path
        let roots = rootURLs.map { canonical($0).path }
        guard let root = roots.first(where: { targetPath.hasPrefix($0 + "/") }) else {
            return []
        }
        var ancestors: [String] = []
        var cursor = canonical(target).deletingLastPathComponent()
        while cursor.path != root, cursor.path.hasPrefix(root + "/") {
            ancestors.append(cursor.path)
            let parent = cursor.deletingLastPathComponent()
            if parent.path == cursor.path {
                break
            }
            cursor = parent
        }
        return ancestors.reversed()
    }
}

struct FolderNode: Identifiable, Hashable, Sendable {
    var id: String {
        url.path
    }

    let url: URL
    let name: String
    let children: [FolderNode]
}

struct CanvasFile: Identifiable, Hashable, Sendable {
    var id: String {
        url.path
    }

    let url: URL
    let name: String
    let modified: Date?
}

enum CanvasOrder {
    static func byRecency(_ files: [CanvasFile]) -> [CanvasFile] {
        files.sorted { lhs, rhs in
            switch (lhs.modified, rhs.modified) {
            case let (left?, right?) where left != right:
                left > right
            case (.some, nil):
                true
            case (nil, .some):
                false
            default:
                lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
        }
    }
}

enum RenameStem {
    static func range(in fileName: String, pathExtension: String) -> NSRange {
        let name = fileName as NSString
        let stem: NSString = pathExtension.lowercased() == "excalidraw"
            ? name.deletingPathExtension as NSString
            : name
        return NSRange(location: 0, length: min(stem.length, name.length))
    }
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
        let listed = entries(in: directory).compactMap { url, values -> CanvasFile? in
            guard isCanvas(url, values: values) else { return nil }
            return CanvasFile(
                url: url,
                name: url.deletingPathExtension().lastPathComponent,
                modified: values.contentModificationDate
            )
        }
        return CanvasOrder.byRecency(listed)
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
        let directory = FolderReveal.canonical(directory)
        let items = entries(in: directory)
        var folders: [FolderNode] = []
        var canvases: [CanvasFile] = []
        for (url, values) in items {
            if values.isDirectory == true, include(url, values: values) {
                folders.append(scanTree(in: FolderReveal.canonical(url), canvasesByFolder: &canvasesByFolder))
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
        canvases = CanvasOrder.byRecency(canvases)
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
