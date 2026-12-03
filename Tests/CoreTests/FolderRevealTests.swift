@testable import Folio
import Foundation
import XCTest

final class FolderRevealTests: XCTestCase {
    func testNestedFolderExpandsOnlyTheFoldersAboveIt() {
        let leaf = FolderNode(url: URL(fileURLWithPath: "/ws/daily/four"), name: "four", children: [])
        let daily = FolderNode(url: URL(fileURLWithPath: "/ws/daily"), name: "daily", children: [leaf])
        let sibling = FolderNode(url: URL(fileURLWithPath: "/ws/shop"), name: "shop", children: [])
        let root = FolderNode(url: URL(fileURLWithPath: "/ws"), name: "ws", children: [daily, sibling])

        XCTAssertEqual(FolderReveal.ancestorPaths(of: "/ws/daily/four", in: [root]), ["/ws/daily"])
        XCTAssertEqual(FolderReveal.ancestorPaths(of: "/ws/daily", in: [root]), [])
        XCTAssertEqual(FolderReveal.ancestorPaths(of: "/ws/missing", in: [root]), [])
    }

    func testAncestorPathsUnderRootsWalksUpWithoutIncludingRoot() {
        let root = URL(fileURLWithPath: "/ws", isDirectory: true)
        let nested = URL(fileURLWithPath: "/ws/daily/four/sub", isDirectory: true)
        let topLevel = URL(fileURLWithPath: "/ws/daily", isDirectory: true)
        let outside = URL(fileURLWithPath: "/other/daily/four", isDirectory: true)

        XCTAssertEqual(
            FolderReveal.ancestorPaths(of: nested, under: [root]),
            ["/ws/daily", "/ws/daily/four"]
        )
        XCTAssertEqual(FolderReveal.ancestorPaths(of: topLevel, under: [root]), [])
        XCTAssertEqual(FolderReveal.ancestorPaths(of: outside, under: [root]), [])
    }
}
