@testable import Folio
import XCTest

final class ExcalidrawReferenceTests: XCTestCase {
    func testAddRejectsSelfAndDuplicate() throws {
        let root = try makeRoot()
        let source = root.appendingPathComponent("notes/plan.excalidraw")
        let target = root.appendingPathComponent("notes/map.excalidraw")
        var document = try emptyDocument()
        XCTAssertEqual(ExcalidrawReferences.add(target: source, source: source, to: &document), .refersToSelf)
        XCTAssertEqual(ExcalidrawReferences.add(target: target, source: source, to: &document), .added)
        XCTAssertEqual(ExcalidrawReferences.add(target: target, source: source, to: &document), .duplicate)
        XCTAssertEqual(ExcalidrawReferences.edges(in: document).count, 1)
        XCTAssertEqual(ExcalidrawReferences.edges(in: document)[0].resolved(from: source).path, target.path)
    }

    func testRewriteFollowsTargetAndSourceMoves() throws {
        let root = try makeRoot()
        let source = root.appendingPathComponent("a/source.excalidraw")
        let movedSource = root.appendingPathComponent("c/d/source.excalidraw")
        let oldTarget = root.appendingPathComponent("b/old.excalidraw")
        let newTarget = root.appendingPathComponent("b/new.excalidraw")
        var document = try emptyDocument()
        XCTAssertEqual(ExcalidrawReferences.add(target: oldTarget, source: source, to: &document), .added)
        let original = try document.data()

        let afterTargetMove = try XCTUnwrap(
            ExcalidrawReferences.rewrite(
                data: original,
                previousSource: source,
                currentSource: source,
                movedFrom: oldTarget,
                movedTo: newTarget
            )
        )
        let retargeted = try ExcalidrawDocumentCodec.parse(afterTargetMove)
        XCTAssertEqual(ExcalidrawReferences.edges(in: retargeted)[0].resolved(from: source).path, newTarget.path)

        let afterSourceMove = try XCTUnwrap(
            ExcalidrawReferences.rewrite(
                data: afterTargetMove,
                previousSource: ExcalidrawReferences.previousLocation(of: movedSource, movedFrom: source, movedTo: movedSource),
                currentSource: movedSource,
                movedFrom: source,
                movedTo: movedSource
            )
        )
        let relocated = try ExcalidrawDocumentCodec.parse(afterSourceMove)
        XCTAssertEqual(ExcalidrawReferences.edges(in: relocated)[0].resolved(from: movedSource).path, newTarget.path)
        XCTAssertNil(
            try ExcalidrawReferences.rewrite(
                data: afterSourceMove,
                previousSource: movedSource,
                currentSource: movedSource,
                movedFrom: root.appendingPathComponent("unused"),
                movedTo: root.appendingPathComponent("elsewhere")
            )
        )
    }

    func testCatalogListsOutgoingInFileOrderAndIncomingByName() throws {
        let root = try makeRoot()
        let plan = root.appendingPathComponent("plan.excalidraw")
        let zeta = root.appendingPathComponent("zeta.excalidraw")
        let alpha = root.appendingPathComponent("alpha.excalidraw")
        let missing = root.appendingPathComponent("gone.excalidraw")
        try write(plan, links: [zeta, missing])
        try write(zeta, links: [plan])
        try write(alpha, links: [])
        let present: Set<String> = [plan.path, zeta.path, alpha.path]
        let catalog = ExcalidrawReferences.catalog(roots: [root], fileExists: { present.contains($0.path) })

        let planItems = catalog.items(for: plan)
        XCTAssertEqual(planItems.map(\.name), ["zeta", "gone", "zeta"])
        XCTAssertEqual(planItems.map(\.direction), [.outgoing, .outgoing, .incoming])
        XCTAssertEqual(planItems.map(\.missing), [false, true, false])
        XCTAssertEqual(catalog.items(for: alpha), [])
        XCTAssertEqual(catalog.items(for: zeta).map(\.direction), [.outgoing, .incoming])
    }

    private func makeRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func emptyDocument() throws -> ExcalidrawDocument {
        try ExcalidrawDocumentCodec.parse(ExcalidrawDocumentCodec.emptyData())
    }

    private func write(_ url: URL, links: [URL]) throws {
        var document = try emptyDocument()
        for link in links {
            XCTAssertEqual(ExcalidrawReferences.add(target: link, source: url, to: &document), .added)
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try document.data().write(to: url)
    }
}
