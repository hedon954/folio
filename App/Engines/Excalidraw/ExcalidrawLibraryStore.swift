import Foundation

@MainActor
final class ExcalidrawLibraryStore: ObservableObject {
    @Published private(set) var itemJSON = "[]"
    private var root: [String: JSONValue] = [
        "type": .string("excalidrawlib"),
        "version": .int(2),
        "libraryItems": .array([])
    ]
    private let fileURL: URL

    init(fileURL: URL = AppLocations.libraryFile) {
        self.fileURL = fileURL
        load()
    }

    func load() {
        guard let data = try? Data(contentsOf: fileURL), let document = try? JSONValue.parse(data: data).object else { return }
        root = document
        publish()
    }

    func merge(data: Data) throws {
        guard let incoming = try JSONValue.parse(data: data).object,
              let items = incoming["libraryItems"]?.array else { throw FolioError.invalidDocument }
        var merged = root["libraryItems"]?.array ?? []
        let existing = Set(merged.compactMap { itemID($0) })
        for item in items {
            guard let id = itemID(item), !existing.contains(id) else { continue }
            merged.append(item)
        }
        root["libraryItems"] = .array(merged)
        try persist()
    }

    func exportData() throws -> Data {
        try JSONValue.object(root).data()
    }

    private func persist() throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try AtomicFileWriter.write(exportData(), to: fileURL)
        publish()
    }

    private func publish() {
        let items = root["libraryItems"] ?? .array([])
        itemJSON = (try? items.data()).map { String(data: $0, encoding: .utf8) ?? "[]" } ?? "[]"
    }

    private func itemID(_ value: JSONValue) -> String? {
        if case let .string(id) = value.object?["id"] {
            return id
        }
        return nil
    }
}
