import Foundation

enum FileNameRules {
    private static let forbidden = CharacterSet(charactersIn: "/:\u{0}")

    static func validate(_ name: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "." || trimmed == ".." || trimmed.rangeOfCharacter(from: forbidden) != nil {
            throw FolioError.invalidName
        }
    }

    static func canvasFileName(from proposed: String) throws -> String {
        try validate(proposed)
        if proposed.lowercased().hasSuffix(".excalidraw") {
            return proposed
        }
        return proposed + ".excalidraw"
    }

    static func uniqueCanvasURL(in directory: URL, stem: String = "Untitled") throws -> URL {
        try uniqueURL(in: directory, fileName: stem + ".excalidraw")
    }

    static func uniqueFolderURL(in directory: URL, stem: String = "Untitled") throws -> URL {
        try uniqueURL(in: directory, fileName: stem)
    }

    static func rejectMove(of url: URL, into destination: URL) throws {
        if PathStatus.isDescendant(destination, of: url) {
            throw FolioError.moveIntoDescendant
        }
    }

    private static func uniqueURL(in directory: URL, fileName: String) throws -> URL {
        let ext = (fileName as NSString).pathExtension
        let stem = (fileName as NSString).deletingPathExtension
        var index = 0
        while true {
            let name = index == 0 ? fileName : "\(stem) \(index)" + (ext.isEmpty ? "" : ".\(ext)")
            let url = directory.appendingPathComponent(name)
            if !PathStatus.occupied(url) {
                return url
            }
            index += 1
            if index > 10000 {
                throw FolioError.alreadyExists(url.path)
            }
        }
    }
}
