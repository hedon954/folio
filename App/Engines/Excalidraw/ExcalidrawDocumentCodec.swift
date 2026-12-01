import Foundation

struct ExcalidrawDocument: Equatable {
    var root: [String: JSONValue]

    var elements: [JSONValue] {
        get { root["elements"]?.array ?? [] }
        set { root["elements"] = .array(newValue) }
    }

    func data() throws -> Data {
        try JSONValue.object(root).data()
    }
}

enum ExcalidrawDocumentCodec {
    static let reservedKeys: Set<String> = ["type", "version", "source", "elements", "appState", "files"]

    static func parse(_ data: Data) throws -> ExcalidrawDocument {
        guard case let .object(root) = try JSONValue.parse(data: data) else {
            throw FolioError.invalidDocument
        }
        let hasElements = root["elements"]?.array != nil
        let isDrawing = root["type"] == .string("excalidraw")
        guard hasElements || isDrawing else { throw FolioError.invalidDocument }
        return ExcalidrawDocument(root: root)
    }

    static func emptyData() throws -> Data {
        try ExcalidrawDocument(root: [
            "type": .string("excalidraw"),
            "version": .int(2),
            "source": .string("https://folio.app"),
            "elements": .array([]),
            "appState": .object(["viewBackgroundColor": .string("#ffffff")]),
            "files": .object([:])
        ]).data()
    }

    static func preservedExtras(in document: ExcalidrawDocument) -> [String: JSONValue] {
        document.root.filter { !reservedKeys.contains($0.key) }
    }
}

struct ExcalidrawTextIndex: CanvasTextMatching {
    func fileMatches(_ data: Data, query: String) -> Bool {
        guard let document = try? ExcalidrawDocumentCodec.parse(data) else { return false }
        let needle = query.lowercased()
        for element in document.elements {
            guard let object = element.object else { continue }
            if object["isDeleted"] == .bool(true) {
                continue
            }
            if case let .string(text) = object["text"], text.lowercased().contains(needle) {
                return true
            }
        }
        return false
    }
}
