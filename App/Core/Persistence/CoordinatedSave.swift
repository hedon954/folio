import Foundation

enum SaveOutcome: Equatable {
    case saved(hash: String)
    case conflict
    case failed
}

enum CoordinatedSave {
    static func write(_ data: Data, to url: URL, expectedHash: String?, force: Bool) -> SaveOutcome {
        let coordinator = NSFileCoordinator()
        var coordinationError: NSError?
        var outcome = SaveOutcome.failed
        coordinator.coordinate(writingItemAt: url, options: .forMerging, error: &coordinationError) { writingURL in
            outcome = writeInsideCoordination(data, to: writingURL, expectedHash: expectedHash, force: force)
        }
        if coordinationError != nil {
            return .failed
        }
        return outcome
    }

    private static func writeInsideCoordination(
        _ data: Data,
        to url: URL,
        expectedHash: String?,
        force: Bool
    ) -> SaveOutcome {
        if PathStatus.isSymlink(url) {
            return .conflict
        }
        if PathStatus.occupied(url) {
            guard let diskHash = try? ContentHash.file(url) else { return .failed }
            if !force, let expectedHash, diskHash != expectedHash {
                return .conflict
            }
        } else if !force, expectedHash != nil {
            return .conflict
        }
        do {
            try AtomicFileWriter.write(data, to: url)
            return .saved(hash: ContentHash.sha256Hex(data))
        } catch {
            return .failed
        }
    }
}
