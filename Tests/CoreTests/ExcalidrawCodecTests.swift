@testable import Folio
import XCTest

final class ExcalidrawCodecTests: XCTestCase {
    func testRoundTripKeepsUnknownKeysCustomDataAndDeletedFiles() throws {
        let raw = """
        {"type":"excalidraw","version":2,"customPluginMeta":{"v":1},\
        "elements":[{"id":"a","type":"image","fileId":"f","isDeleted":true,"customData":{"k":"v"}}],\
        "files":{"f":{"id":"f","mimeType":"image/png","dataURL":"data:image/png;base64,QQ=="}}}
        """
        let document = try ExcalidrawDocumentCodec.parse(Data(raw.utf8))
        let again = try ExcalidrawDocumentCodec.parse(document.data())
        XCTAssertEqual(ExcalidrawDocumentCodec.preservedExtras(in: again)["customPluginMeta"], .object(["v": .int(1)]))
        let element = try XCTUnwrap(again.elements.first?.object)
        XCTAssertEqual(element["isDeleted"], .bool(true))
        XCTAssertEqual(element["customData"], .object(["k": .string("v")]))
        XCTAssertNotNil(again.root["files"]?.object?["f"])
    }

    func testSearchSkipsDeletedText() {
        let index = ExcalidrawTextIndex()
        let source = """
        {"type":"excalidraw","version":2,\
        "elements":[{"text":"visible","isDeleted":false},{"text":"gone","isDeleted":true}],\
        "files":{"huge":"ignored"}}
        """
        let raw = Data(source.utf8)
        XCTAssertTrue(index.fileMatches(raw, query: "Visible"))
        XCTAssertFalse(index.fileMatches(raw, query: "gone"))
    }
}
