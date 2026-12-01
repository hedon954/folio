import Foundation

enum SyncPhase: Equatable, Sendable {
    case clean
    case dirty
    case saving
    case conflict
    case closing
}

enum DiskObservation: Equatable, Sendable {
    case matchesBaseline
    case externalModification(hash: String)
    case missing
}

enum DiskEffect: Equatable, Sendable {
    case ignore
    case silentReload(hash: String)
    case conflict
}

struct DocumentSync: Equatable, Sendable {
    var phase: SyncPhase
    var lastSyncedDiskHash: String
    var editedDuringSave = false

    var blocksClose: Bool {
        phase == .conflict
    }

    mutating func noteEdit() {
        switch phase {
        case .clean, .dirty:
            phase = .dirty
        case .saving, .closing:
            editedDuringSave = true
        case .conflict:
            break
        }
    }

    mutating func beginSave() -> Bool {
        guard phase == .dirty else { return false }
        phase = .saving
        return true
    }

    mutating func saveSucceeded(hash: String) {
        lastSyncedDiskHash = hash
        guard phase != .conflict else { return }
        if editedDuringSave {
            editedDuringSave = false
            phase = .dirty
        } else {
            phase = .clean
        }
    }

    mutating func saveFailed() {
        if phase == .saving {
            phase = .dirty
        }
    }

    mutating func observe(_ observation: DiskObservation) -> DiskEffect {
        switch (phase, observation) {
        case (_, .matchesBaseline):
            return .ignore
        case let (.clean, .externalModification(hash)):
            return .silentReload(hash: hash)
        case (.clean, .missing),
             (.dirty, _),
             (.saving, _),
             (.closing, _),
             (.conflict, _):
            phase = .conflict
            return .conflict
        }
    }

    mutating func beginClose() -> Bool {
        guard phase != .conflict else { return false }
        phase = .closing
        return true
    }

    mutating func acceptDisk(hash: String) {
        lastSyncedDiskHash = hash
        editedDuringSave = false
        phase = .clean
    }
}
