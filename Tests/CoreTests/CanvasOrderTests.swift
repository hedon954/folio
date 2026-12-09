@testable import Folio
import Foundation
import XCTest

final class CanvasOrderTests: XCTestCase {
    func testLaterDatePrecedesEarlierDate() {
        let older = file("beta", modified: date(1))
        let newer = file("alpha", modified: date(2))

        XCTAssertEqual(CanvasOrder.byRecency([older, newer]).map(\.name), ["alpha", "beta"])
    }

    func testMissingDateFollowsDatedFiles() {
        let dated = file("beta", modified: date(1))
        let undated = file("alpha", modified: nil)

        XCTAssertEqual(CanvasOrder.byRecency([undated, dated]).map(\.name), ["beta", "alpha"])
    }

    func testEqualDatesFollowLocalizedNameOrder() {
        let zeta = file("zeta", modified: date(1))
        let alpha = file("alpha", modified: date(1))
        let undatedZeta = file("zeta", modified: nil)
        let undatedAlpha = file("alpha", modified: nil)

        XCTAssertEqual(CanvasOrder.byRecency([zeta, alpha]).map(\.name), ["alpha", "zeta"])
        XCTAssertEqual(CanvasOrder.byRecency([undatedZeta, undatedAlpha]).map(\.name), ["alpha", "zeta"])
    }

    private func file(_ name: String, modified: Date?) -> CanvasFile {
        CanvasFile(url: URL(fileURLWithPath: "/drawings/\(name).excalidraw"), name: name, modified: modified)
    }

    private func date(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSince1970: seconds)
    }
}
