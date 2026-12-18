@testable import Folio
import XCTest

final class WorkspaceMoveTests: XCTestCase {
    func testDroppingOntoTheCurrentParentDoesNothing() throws {
        let parent = canonical("/tmp/folio-move/parent")
        let item = parent.appendingPathComponent("Notes.excalidraw")
        let plan = try WorkspaceMove.plan(item: item, into: parent, occupied: { _ in true })
        XCTAssertEqual(plan, .unchanged)
    }

    func testDroppingAFolderOntoItselfDoesNothing() throws {
        let folder = canonical("/tmp/folio-move/box")
        let plan = try WorkspaceMove.plan(item: folder, into: folder, occupied: { _ in true })
        XCTAssertEqual(plan, .unchanged)
    }

    func testNameCollisionIsRejected() {
        let parent = canonical("/tmp/folio-move/parent")
        let item = parent.appendingPathComponent("Notes.excalidraw")
        let other = canonical("/tmp/folio-move/other")
        let destination = other.appendingPathComponent("Notes.excalidraw")
        XCTAssertThrowsError(try WorkspaceMove.plan(item: item, into: other, occupied: { _ in true })) { error in
            XCTAssertEqual(error as? FolioError, .alreadyExists(destination.path))
        }
    }

    func testMovingAFolderIntoADescendantIsRejected() {
        let folder = canonical("/tmp/folio-move/box")
        let child = folder.appendingPathComponent("nested", isDirectory: true)
        XCTAssertThrowsError(try WorkspaceMove.plan(item: folder, into: child, occupied: { _ in false })) { error in
            XCTAssertEqual(error as? FolioError, .moveIntoDescendant)
        }
    }

    func testAFreeFolderBecomesTheDestination() throws {
        let parent = canonical("/tmp/folio-move/parent")
        let item = parent.appendingPathComponent("Notes.excalidraw")
        let other = canonical("/tmp/folio-move/other")
        let plan = try WorkspaceMove.plan(item: item, into: other, occupied: { _ in false })
        XCTAssertEqual(plan, .move(other.appendingPathComponent("Notes.excalidraw")))
    }

    func testDropVerdictClassifiesEveryCase() {
        let root = canonical("/tmp/folio-move")
        let folder = root.appendingPathComponent("box", isDirectory: true)
        let child = folder.appendingPathComponent("nested", isDirectory: true)
        let other = root.appendingPathComponent("other", isDirectory: true)
        let file = folder.appendingPathComponent("Notes.excalidraw")

        XCTAssertEqual(
            WorkspaceMove.verdict(item: root, into: other, isProtectedRoot: true, occupied: { _ in false }),
            .protectedRoot
        )
        XCTAssertEqual(
            WorkspaceMove.verdict(item: folder, into: child, isProtectedRoot: false, occupied: { _ in false }),
            .descendant
        )
        XCTAssertEqual(
            WorkspaceMove.verdict(item: file, into: folder, isProtectedRoot: false, occupied: { _ in true }),
            .unchanged
        )
        XCTAssertEqual(
            WorkspaceMove.verdict(item: file, into: other, isProtectedRoot: false, occupied: { _ in true }),
            .alreadyExists(other.appendingPathComponent("Notes.excalidraw").path)
        )
        XCTAssertEqual(
            WorkspaceMove.verdict(item: file, into: other, isProtectedRoot: false, occupied: { _ in false }),
            .move(other.appendingPathComponent("Notes.excalidraw"))
        )
    }

    private func canonical(_ path: String) -> URL {
        FolderReveal.canonical(URL(fileURLWithPath: path, isDirectory: true))
    }
}
