@testable import Folio
import Foundation
import XCTest

final class ColumnWidthPolicyTests: XCTestCase {
    private let fixedCharWidth: ColumnWidthPolicy.TextMeasurer = { text, _ in
        CGFloat(text.count) * 8
    }

    func testShortFolderNamesClampToSidebarMinimum() {
        let root = FolderNode(
            url: URL(fileURLWithPath: "/tmp/ws"),
            name: "ws",
            children: [
                FolderNode(url: URL(fileURLWithPath: "/tmp/ws/a"), name: "a", children: []),
                FolderNode(url: URL(fileURLWithPath: "/tmp/ws/bc"), name: "bc", children: [])
            ]
        )
        let width = ColumnWidthPolicy.sidebarWidth(roots: [root], measure: fixedCharWidth)
        XCTAssertEqual(width, ColumnWidthPolicy.sidebarMin)
    }

    func testLongerAndNestedFoldersExpandSidebarUpToMaximum() {
        let deepChild = FolderNode(
            url: URL(fileURLWithPath: "/tmp/ws/a/b/c"),
            name: "architecture-notes",
            children: []
        )
        let mid = FolderNode(url: URL(fileURLWithPath: "/tmp/ws/a/b"), name: "mid", children: [deepChild])
        let root = FolderNode(url: URL(fileURLWithPath: "/tmp/ws"), name: "ws", children: [mid])

        let fitted = ColumnWidthPolicy.sidebarWidth(roots: [root], measure: fixedCharWidth)
        XCTAssertGreaterThan(fitted, ColumnWidthPolicy.sidebarMin)
        XCTAssertLessThanOrEqual(fitted, ColumnWidthPolicy.sidebarMax)

        let hugeChild = FolderNode(
            url: URL(fileURLWithPath: "/tmp/ws/huge"),
            name: String(repeating: "very-long-folder-", count: 6),
            children: []
        )
        let clampedRoot = FolderNode(url: URL(fileURLWithPath: "/tmp/ws"), name: "ws", children: [hugeChild])
        XCTAssertEqual(
            ColumnWidthPolicy.sidebarWidth(roots: [clampedRoot], measure: fixedCharWidth),
            ColumnWidthPolicy.sidebarMax
        )
    }

    func testListWidthFitsLongestFileNameAndClampsBounds() {
        let shortFiles = [
            CanvasFile(url: URL(fileURLWithPath: "/tmp/ws/a.excalidraw"), name: "a", modified: nil)
        ]
        XCTAssertEqual(
            ColumnWidthPolicy.listWidth(folderName: "短", files: shortFiles, measure: fixedCharWidth),
            ColumnWidthPolicy.listMin
        )

        let mediumFiles = [
            CanvasFile(url: URL(fileURLWithPath: "/tmp/ws/m.excalidraw"), name: "payment-checkout-flow-v2", modified: nil)
        ]
        let mediumWidth = ColumnWidthPolicy.listWidth(folderName: "电商", files: mediumFiles, measure: fixedCharWidth)
        XCTAssertGreaterThan(mediumWidth, ColumnWidthPolicy.listMin)
        XCTAssertLessThanOrEqual(mediumWidth, ColumnWidthPolicy.listMax)

        let hugeFiles = [
            CanvasFile(
                url: URL(fileURLWithPath: "/tmp/ws/h.excalidraw"),
                name: String(repeating: "extremely-long-diagram-", count: 5),
                modified: nil
            )
        ]
        XCTAssertEqual(
            ColumnWidthPolicy.listWidth(folderName: "电商", files: hugeFiles, measure: fixedCharWidth),
            ColumnWidthPolicy.listMax
        )
    }
}
