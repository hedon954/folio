@testable import Folio
import XCTest

final class FileTruthTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testAtomicWriteReplacesBytesAndLeavesNoTempFile() throws {
        let url = directory.appendingPathComponent("drawing.excalidraw")
        try Data("old".utf8).write(to: url)
        try AtomicFileWriter.write(Data("new".utf8), to: url)
        XCTAssertEqual(try Data(contentsOf: url), Data("new".utf8))
        XCTAssertTrue(AtomicFileWriter.leftoverTemps(in: directory).isEmpty)
    }

    func testFailedWriteLeavesTheOriginalUntouched() throws {
        let url = directory.appendingPathComponent("drawing.excalidraw")
        try Data("safe".utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: directory.path)
        XCTAssertThrowsError(try AtomicFileWriter.write(Data("nope".utf8), to: directory.appendingPathComponent("other.excalidraw")))
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path)
        XCTAssertEqual(try Data(contentsOf: url), Data("safe".utf8))
    }

    func testIdentitySurvivesRenameAndMoveButNotCopy() throws {
        let original = directory.appendingPathComponent("one.excalidraw")
        try Data("{}".utf8).write(to: original)
        let identity = try FileIdentity.resolve(url: original)
        let renamed = directory.appendingPathComponent("two.excalidraw")
        try FileManager.default.moveItem(at: original, to: renamed)
        XCTAssertEqual(try FileIdentity.resolve(url: renamed), identity)
        let nested = directory.appendingPathComponent("nested", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        let moved = nested.appendingPathComponent("two.excalidraw")
        try FileManager.default.moveItem(at: renamed, to: moved)
        XCTAssertEqual(try FileIdentity.resolve(url: moved), identity)
        let copy = directory.appendingPathComponent("copy.excalidraw")
        try FileManager.default.copyItem(at: moved, to: copy)
        XCTAssertNotEqual(try FileIdentity.resolve(url: copy), identity)
    }

    func testCoordinatedSaveRefusesExternalChangeAndMissingFile() throws {
        let url = directory.appendingPathComponent("drawing.excalidraw")
        let original = Data("v1".utf8)
        try original.write(to: url)
        let hash = ContentHash.sha256Hex(original)
        try Data("external".utf8).write(to: url)
        XCTAssertEqual(CoordinatedSave.write(Data("local".utf8), to: url, expectedHash: hash, force: false), .conflict)
        XCTAssertEqual(try Data(contentsOf: url), Data("external".utf8))
        try FileManager.default.removeItem(at: url)
        XCTAssertEqual(CoordinatedSave.write(Data("local".utf8), to: url, expectedHash: hash, force: false), .conflict)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testNamesRejectTraversalAndExistingTargets() throws {
        XCTAssertThrowsError(try FileNameRules.validate("a/b"))
        XCTAssertThrowsError(try FileNameRules.validate("."))
        let url = directory.appendingPathComponent("Untitled.excalidraw")
        try Data("x".utf8).write(to: url)
        let unique = try FileNameRules.uniqueCanvasURL(in: directory)
        XCTAssertEqual(unique.lastPathComponent, "Untitled 1.excalidraw")
        let folder = directory.appendingPathComponent("box", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        XCTAssertThrowsError(try FileNameRules.rejectMove(of: directory, into: folder))
    }
}
