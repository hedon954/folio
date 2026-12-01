import Foundation

enum AtomicFileWriter {
    static func write(_ data: Data, to url: URL) throws {
        if PathStatus.isSymlink(url) {
            throw FolioError.alreadyExists(url.path)
        }
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let temp = directory.appendingPathComponent(".folio-tmp-\(UUID().uuidString).excalidraw")
        do {
            FileManager.default.createFile(atPath: temp.path, contents: nil)
            let handle = try FileHandle(forWritingTo: temp)
            try handle.write(contentsOf: data)
            if fcntl(handle.fileDescriptor, F_FULLFSYNC) != 0 {
                try? handle.close()
                throw FolioError.writeFailed(url.path)
            }
            try handle.close()
            if PathStatus.occupied(url) {
                _ = try FileManager.default.replaceItemAt(url, withItemAt: temp)
            } else {
                try FileManager.default.moveItem(at: temp, to: url)
            }
        } catch {
            try? FileManager.default.removeItem(at: temp)
            if error is FolioError {
                throw error
            }
            throw FolioError.writeFailed(url.path)
        }
        if leftoverTemps(in: directory).contains(where: { $0.lastPathComponent == temp.lastPathComponent }) {
            try? FileManager.default.removeItem(at: temp)
        }
    }

    static func leftoverTemps(in directory: URL) -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        return names.filter { $0.hasPrefix(".folio-tmp-") }.map { directory.appendingPathComponent($0) }
    }
}
