@testable import Folio
import XCTest

final class SearchAndAssetTests: XCTestCase {
    func testOnlyTheLatestSearchIsPublished() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        for index in 0 ..< 100 {
            let body = #"{"type":"excalidraw","version":2,"elements":[{"text":"alpha","isDeleted":false}]}"#
            try Data(body.utf8).write(to: root.appendingPathComponent("file-\(index).excalidraw"))
        }
        let last = root.appendingPathComponent("last-match.excalidraw")
        try Data(#"{"type":"excalidraw","version":2,"elements":[{"text":"omega","isDeleted":false}]}"#.utf8).write(to: last)
        let engine = WorkspaceSearchEngine(matcher: PausingTextIndex())
        let older = Task { await engine.search(query: "alpha", roots: [root]) }
        try await Task.sleep(nanoseconds: 50_000_000)
        await engine.search(query: "omega", roots: [root])
        await older.value
        let published = await engine.published
        XCTAssertEqual(published.map(\.title), ["last-match"])
    }

    func testAssetPolicyRejectsForeignPathsAndMissingTokens() {
        let token = "abc"
        XCTAssertEqual(AssetRequestPolicy.decide(method: "POST", path: "/\(token)/index.html", token: token), .forbidden)
        XCTAssertEqual(AssetRequestPolicy.decide(method: "GET", path: "/other/index.html", token: token), .forbidden)
        XCTAssertEqual(AssetRequestPolicy.decide(method: "GET", path: "/\(token)/../secret", token: token), .forbidden)
        XCTAssertEqual(
            AssetRequestPolicy.decide(method: "GET", path: "/\(token)/index.html", token: token),
            .allow(relativePath: "index.html")
        )
    }

    func testLoopbackServesOnlyTokenPrefixedFiles() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("ok".utf8).write(to: root.appendingPathComponent("index.html"))
        let server = LoopbackAssetServer(root: root, token: "token")
        try server.start()
        defer { server.stop() }
        let base = try XCTUnwrap(server.baseURL())
        let good = try await URLSession.shared.data(from: base.appendingPathComponent("index.html"))
        XCTAssertEqual(good.0, Data("ok".utf8))
        var parts = try XCTUnwrap(URLComponents(url: base, resolvingAgainstBaseURL: false))
        parts.path = "/index.html"
        let blocked = try await URLSession.shared.data(from: XCTUnwrap(parts.url))
        XCTAssertEqual((blocked.1 as? HTTPURLResponse)?.statusCode, 403)
    }
}

private struct PausingTextIndex: CanvasTextMatching {
    func fileMatches(_ data: Data, query: String) -> Bool {
        if query == "alpha" {
            Thread.sleep(forTimeInterval: 0.02)
        }
        return ExcalidrawTextIndex().fileMatches(data, query: query)
    }
}
