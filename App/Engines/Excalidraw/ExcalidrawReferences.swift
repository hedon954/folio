import Foundation

enum ExcalidrawReferences {
    static let storageKey = "folioReferences"

    struct Edge: Equatable, Sendable {
        var relativePath: String

        func resolved(from source: URL) -> URL {
            var url = source.deletingLastPathComponent()
            for part in relativePath.split(separator: "/") {
                if part == ".." {
                    url.deleteLastPathComponent()
                } else if part != "." {
                    url.append(path: String(part), directoryHint: .notDirectory)
                }
            }
            return url.standardizedFileURL
        }
    }

    enum Mutation: Equatable, Sendable {
        case added
        case duplicate
        case refersToSelf
    }

    enum Direction: Equatable, Sendable {
        case outgoing
        case incoming
    }

    struct Item: Identifiable, Equatable, Sendable {
        var id: String
        var url: URL
        var name: String
        var missing: Bool
        var direction: Direction
        var owner: URL
        var linkedURL: URL
    }

    struct Catalog: Equatable, Sendable {
        var itemsByFile: [String: [Item]]

        static let empty = Catalog(itemsByFile: [:])

        func items(for file: URL) -> [Item] {
            itemsByFile[canonical(file).path] ?? []
        }
    }

    static func canonical(_ url: URL) -> URL {
        url.standardizedFileURL
    }

    static func edges(in document: ExcalidrawDocument) -> [Edge] {
        guard let values = document.root[storageKey]?.array else { return [] }
        return values.compactMap { value in
            guard case let .string(path) = value.object?["path"], !path.isEmpty else { return nil }
            return Edge(relativePath: path)
        }
    }

    static func add(target: URL, source: URL, to document: inout ExcalidrawDocument) -> Mutation {
        let sourceURL = canonical(source)
        let targetURL = canonical(target)
        if sourceURL.path == targetURL.path {
            return .refersToSelf
        }
        var existing = edges(in: document)
        if existing.contains(where: { $0.resolved(from: sourceURL).path == targetURL.path }) {
            return .duplicate
        }
        existing.append(Edge(relativePath: relativePath(from: sourceURL, to: targetURL)))
        document.root[storageKey] = encoded(existing)
        return .added
    }

    static func remove(target: URL, source: URL, from document: inout ExcalidrawDocument) {
        let sourceURL = canonical(source)
        let targetPath = canonical(target).path
        let remaining = edges(in: document).filter { $0.resolved(from: sourceURL).path != targetPath }
        store(remaining, in: &document)
    }

    static func replace(target: URL, with replacement: URL, source: URL, in document: inout ExcalidrawDocument) -> Mutation {
        if canonical(source).path == canonical(replacement).path {
            return .refersToSelf
        }
        remove(target: target, source: source, from: &document)
        return add(target: replacement, source: source, to: &document)
    }

    static func rewrite(data: Data, previousSource: URL, currentSource: URL, movedFrom: URL, movedTo: URL) throws -> Data? {
        var document = try ExcalidrawDocumentCodec.parse(data)
        let current = edges(in: document)
        guard !current.isEmpty else { return nil }
        var changed = false
        var updated: [Edge] = []
        for edge in current {
            let resolved = edge.resolved(from: previousSource)
            let moved = relocated(resolved, from: movedFrom, to: movedTo)
            let relative = relativePath(from: currentSource, to: moved)
            if relative != edge.relativePath {
                changed = true
            }
            updated.append(Edge(relativePath: relative))
        }
        guard changed else { return nil }
        store(updated, in: &document)
        return try document.data()
    }

    static func catalog(roots: [URL], fileExists: (URL) -> Bool = { PathStatus.occupied($0) && !$0.hasDirectoryPath }) -> Catalog {
        let files = WorkspaceScanner.canvasFiles(under: roots)
        var outgoing: [String: [Item]] = [:]
        var incomingPairs: [(target: URL, owner: URL)] = []
        for file in files {
            let source = canonical(file)
            guard let data = try? Data(contentsOf: source), let document = try? ExcalidrawDocumentCodec.parse(data) else { continue }
            var items: [Item] = []
            for edge in edges(in: document) {
                let target = edge.resolved(from: source)
                let missing = !isReferenceFile(target, fileExists: fileExists)
                items.append(item(url: target, missing: missing, direction: .outgoing, owner: source, linkedURL: target))
                if !missing {
                    incomingPairs.append((target, source))
                }
            }
            if !items.isEmpty {
                outgoing[source.path] = items
            }
        }
        var incoming: [String: [Item]] = [:]
        for pair in incomingPairs {
            let target = canonical(pair.target)
            incoming[target.path, default: []].append(
                item(url: pair.owner, missing: false, direction: .incoming, owner: pair.owner, linkedURL: target)
            )
        }
        var merged = outgoing
        for (path, items) in incoming {
            let sorted = items.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            merged[path, default: []].append(contentsOf: sorted)
        }
        return Catalog(itemsByFile: merged)
    }

    static func relativePath(from source: URL, to target: URL) -> String {
        let start = canonical(source).deletingLastPathComponent().pathComponents
        let end = canonical(target).pathComponents
        var shared = 0
        while shared < start.count, shared < end.count, start[shared] == end[shared] {
            shared += 1
        }
        let ascent = Array(repeating: "..", count: max(0, start.count - shared))
        return (ascent + end[shared...]).joined(separator: "/")
    }

    static func previousLocation(of current: URL, movedFrom: URL, movedTo: URL) -> URL {
        relocated(current, from: movedTo, to: movedFrom)
    }

    static func relocated(_ url: URL, from oldRoot: URL, to newRoot: URL) -> URL {
        let path = canonical(url).path
        let source = canonical(oldRoot).path
        let destination = canonical(newRoot)
        if path == source {
            return destination
        }
        let prefix = source + "/"
        guard path.hasPrefix(prefix) else { return canonical(url) }
        return destination.appendingPathComponent(String(path.dropFirst(prefix.count)))
    }

    private static func isReferenceFile(_ url: URL, fileExists: (URL) -> Bool) -> Bool {
        url.pathExtension.lowercased() == "excalidraw" && fileExists(url)
    }

    private static func item(url: URL, missing: Bool, direction: Direction, owner: URL, linkedURL: URL) -> Item {
        let name = url.deletingPathExtension().lastPathComponent
        return Item(
            id: "\(direction)-\(owner.path)-\(linkedURL.path)",
            url: url,
            name: name,
            missing: missing,
            direction: direction,
            owner: owner,
            linkedURL: linkedURL
        )
    }

    private static func store(_ edges: [Edge], in document: inout ExcalidrawDocument) {
        if edges.isEmpty {
            document.root.removeValue(forKey: storageKey)
        } else {
            document.root[storageKey] = encoded(edges)
        }
    }

    private static func encoded(_ edges: [Edge]) -> JSONValue {
        .array(edges.map { .object(["path": .string($0.relativePath)]) })
    }
}
