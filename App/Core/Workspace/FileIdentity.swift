import Foundation

struct FileIdentity: Hashable, Codable, Sendable {
    let volumeID: Data
    let fileID: Data

    var token: String {
        "\(volumeID.base64EncodedString()).\(fileID.base64EncodedString())"
    }

    static func resolve(url: URL) throws -> FileIdentity {
        let resolved = url.standardizedFileURL.resolvingSymlinksInPath()
        let keys: Set<URLResourceKey> = [.volumeIdentifierKey, .fileResourceIdentifierKey]
        let values = try resolved.resourceValues(forKeys: keys)
        guard let fileData = data(from: values.fileResourceIdentifier) else {
            throw FolioError.unresolvableFileIdentity(resolved.path)
        }
        let volumeData = data(from: values.volumeIdentifier) ?? Data()
        return FileIdentity(volumeID: volumeData, fileID: fileData)
    }

    private static func data(from value: Any?) -> Data? {
        if let data = value as? Data {
            return data
        }
        if let data = value as? NSData {
            return data as Data
        }
        return nil
    }
}
