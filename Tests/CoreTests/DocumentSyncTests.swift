@testable import Folio
import XCTest

final class DocumentSyncTests: XCTestCase {
    func testCleanExternalModificationReloadsAndDeleteConflicts() {
        var sync = DocumentSync(phase: .clean, lastSyncedDiskHash: "aaa")
        XCTAssertEqual(sync.observe(.externalModification(hash: "bbb")), .silentReload(hash: "bbb"))
        XCTAssertEqual(sync.phase, .clean)

        XCTAssertEqual(sync.observe(.missing), .conflict)
        XCTAssertEqual(sync.phase, .conflict)
        XCTAssertFalse(sync.beginClose())
        XCTAssertTrue(sync.blocksClose)
    }

    func testDirtyExternalChangeDoesNotAuthorizeOverwrite() {
        var sync = DocumentSync(phase: .dirty, lastSyncedDiskHash: "aaa")
        XCTAssertEqual(sync.observe(.externalModification(hash: "ccc")), .conflict)
        XCTAssertFalse(sync.beginSave())
    }

    func testDeletedFileWhileDirtyStaysInConflict() {
        var sync = DocumentSync(phase: .dirty, lastSyncedDiskHash: "aaa")
        XCTAssertEqual(sync.observe(.missing), .conflict)
        XCTAssertEqual(sync.phase, .conflict)
    }

    func testEditDuringSaveStaysDirty() {
        var sync = DocumentSync(phase: .dirty, lastSyncedDiskHash: "aaa")
        XCTAssertTrue(sync.beginSave())
        sync.noteEdit()
        sync.saveSucceeded(hash: "bbb")
        XCTAssertEqual(sync.phase, .dirty)
        XCTAssertEqual(sync.lastSyncedDiskHash, "bbb")
    }
}
