import Foundation

enum WorkspaceMove {
    enum Plan: Equatable {
        case unchanged
        case move(URL)
    }

    enum DropVerdict: Equatable {
        case move(URL)
        case unchanged
        case descendant
        case alreadyExists(String)
        case protectedRoot
    }

    /// Decides a drag into `folder` without touching disk. `occupied` reports whether the
    /// destination path already exists, including a dangling symlink.
    static func plan(item: URL, into folder: URL, occupied: (URL) -> Bool) throws -> Plan {
        let item = FolderReveal.canonical(item)
        let folder = FolderReveal.canonical(folder)
        if folder.path == item.path || folder.path == item.deletingLastPathComponent().path {
            return .unchanged
        }
        try FileNameRules.rejectMove(of: item, into: folder)
        let destination = folder.appendingPathComponent(item.lastPathComponent)
        if occupied(destination) {
            throw FolioError.alreadyExists(destination.path)
        }
        return .move(destination)
    }

    static func verdict(
        item: URL,
        into folder: URL,
        isProtectedRoot: Bool,
        occupied: (URL) -> Bool
    ) -> DropVerdict {
        if isProtectedRoot {
            return .protectedRoot
        }
        do {
            switch try plan(item: item, into: folder, occupied: occupied) {
            case .unchanged:
                return .unchanged
            case let .move(destination):
                return .move(destination)
            }
        } catch FolioError.moveIntoDescendant {
            return .descendant
        } catch let FolioError.alreadyExists(path) {
            return .alreadyExists(path)
        } catch {
            return .protectedRoot
        }
    }
}
