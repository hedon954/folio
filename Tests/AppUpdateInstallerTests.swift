@testable import SwiftApp
import XCTest

final class AppUpdateInstallerTests: XCTestCase {
    func testDownloadDigestMismatchRejectsPackage() throws {
        let file = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
        try Data("abc".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        try AppUpdateInstaller.verifyDigest(at: file, expected: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        XCTAssertThrowsError(try AppUpdateInstaller.verifyDigest(at: file, expected: String(repeating: "0", count: 64)))
    }

    func testReleaseRequiresOneVerifiableDiskImageForInstallation() throws {
        let repo = try XCTUnwrap(ReleaseRepository("acme/app"))
        let digest = "sha256:" + String(repeating: "a", count: 64)
        func offer(_ assets: [[String: String]]) throws -> AppUpdateOffer {
            let release: [String: Any] = [
                "tag_name": "v2", "draft": false, "prerelease": false, "assets": assets, "body": "## Changes\n- **Fixed**"
            ]
            let data = try JSONSerialization.data(withJSONObject: release)
            return try XCTUnwrap(GitHubReleaseFeed.offer(from: data, status: 200, repository: repo, current: "1"))
        }
        let image = ["name": "Mac.App-2.dmg", "digest": digest]
        let valid = try offer([image, ["name": "Mac.App-2.dmg.sha256"]])
        XCTAssertEqual(valid.asset?.url.absoluteString, "https://github.com/acme/app/releases/download/v2/Mac.App-2.dmg")
        XCTAssertEqual(valid.notes, "## Changes\n- **Fixed**")
        XCTAssertNil(try offer([image, image]).asset)
        XCTAssertNil(try offer([["name": "bad.dmg"]]).asset)
        XCTAssertNil(try offer([["name": "../bad.dmg", "digest": digest]]).asset)
    }
}
