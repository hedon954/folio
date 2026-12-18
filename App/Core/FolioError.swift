import Foundation

enum FolioError: Error, Equatable {
    case invalidDocument
    case unresolvableFileIdentity(String)
    case invalidName
    case alreadyExists(String)
    case rootIsProtected
    case moveIntoDescendant
    case moveBlockedByConflict
    case writeFailed(String)
    case assetUnavailable
    case engineTimedOut
}

extension FolioError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .invalidDocument:
            String(localized: "This Excalidraw file cannot be read.")
        case let .unresolvableFileIdentity(path):
            String(localized: "The file could not be identified: \(path)")
        case .invalidName:
            String(localized: "That name cannot be used.")
        case let .alreadyExists(path):
            String(localized: "A file already exists at \(path).")
        case .rootIsProtected:
            String(localized: "A workspace folder can only be removed from the workspace.")
        case .moveIntoDescendant:
            String(localized: "A folder cannot be moved into itself.")
        case .moveBlockedByConflict:
            String(localized: "Resolve the file conflict before moving.")
        case let .writeFailed(path):
            String(localized: "The file could not be saved: \(path)")
        case .assetUnavailable:
            String(localized: "The drawing engine resources are missing.")
        case .engineTimedOut:
            String(localized: "The drawing engine did not respond.")
        }
    }
}
