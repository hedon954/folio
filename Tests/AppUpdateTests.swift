@testable import Folio
import XCTest

final class AppUpdateTests: XCTestCase {
    func testRepositoryRoutesAndStableVersions() throws {
        let repo = try XCTUnwrap(ReleaseRepository("acme/desktop-app"))
        XCTAssertEqual(repo.apiURL.absoluteString, "https://api.github.com/repos/acme/desktop-app/releases/latest")
        for invalid in ["", "https://github.com/acme/app", "acme/..", "acme/app/issues"] {
            XCTAssertNil(ReleaseRepository(invalid))
        }
        let data = Data(#"{"tag_name":"v1.10","draft":false,"prerelease":false,"body":"Notes"}"#.utf8)
        let offer = try XCTUnwrap(GitHubReleaseFeed.offer(from: data, status: 200, repository: repo, current: "1.9.9"))
        XCTAssertEqual(offer.url.absoluteString, "https://github.com/acme/desktop-app/releases/tag/v1.10")
        XCTAssertEqual(offer.notes, "Notes")
        for version in ["1.10.0", "2.0"] {
            XCTAssertNil(try GitHubReleaseFeed.offer(from: data, status: 200, repository: repo, current: version))
        }
        XCTAssertNil(AppVersion("v2.0-rc1"))
        for code in [403, 404, 429, 500] {
            XCTAssertThrowsError(try GitHubReleaseFeed.offer(from: data, status: code, repository: repo, current: "1"))
        }
        let preview = Data(#"{"tag_name":"v3","draft":false,"prerelease":true}"#.utf8)
        XCTAssertThrowsError(try GitHubReleaseFeed.offer(from: preview, status: 200, repository: repo, current: "1"))
    }

    @MainActor
    func testAutomaticCheckAcrossLaunchesAndManualOverride() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let repo = try XCTUnwrap(ReleaseRepository("acme/app"))
        let offer = AppUpdateOffer(version: "v2", notes: "", url: repo.releaseURL(tag: "v2"))
        func launch() -> AppUpdateCenter {
            AppUpdateCenter(repository: repo, version: "1", defaults: defaults) { _, _ in offer }
        }
        let now = Date()
        let first = launch()
        XCTAssertFalse(first.checksOnLaunch)
        first.checksOnLaunch = true
        await first.startIfNeeded(now: now)
        XCTAssertEqual(first.status, .available(offer))
        XCTAssertTrue(first.showsBanner)
        let second = launch()
        await second.startIfNeeded(now: now.addingTimeInterval(86399))
        XCTAssertEqual(second.status, .idle)
        let nextDay = launch()
        await nextDay.startIfNeeded(now: now.addingTimeInterval(86400))
        XCTAssertTrue(nextDay.showsBanner)
        await second.checkManually()
        XCTAssertEqual(second.status, .available(offer))
        XCTAssertFalse(second.showsBanner)
    }

    @MainActor
    func testQuietFailureRetryAndUnconfiguredRepository() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let unconfigured = AppUpdateCenter(repository: nil, defaults: defaults) { _, _ in
            XCTFail("Unconfigured apps must not contact GitHub.")
            return nil
        }
        unconfigured.checksOnLaunch = true
        await unconfigured.startIfNeeded()
        await unconfigured.checkManually()
        XCTAssertEqual(unconfigured.status, .idle)
        let repo = try XCTUnwrap(ReleaseRepository("acme/app"))
        let failed = AppUpdateCenter(repository: repo, defaults: defaults) { _, _ in throw ReleaseFeedError.unavailable }
        await failed.startIfNeeded()
        XCTAssertEqual(failed.status, .idle)
        await failed.checkManually()
        XCTAssertEqual(failed.status, .failed(ReleaseFeedError.unavailable.localizedDescription))
        let retry = AppUpdateCenter(repository: repo, defaults: defaults) { _, _ in nil }
        await retry.checkManually()
        XCTAssertEqual(retry.status, .upToDate)
    }

    func testDownloadRoutesTryHTTPProxyBeforeSOCKSAndDirect() {
        let proxies: [[String: Any]] = [
            [
                kCFProxyTypeKey as String: kCFProxyTypeHTTPS as String,
                kCFProxyHostNameKey as String: "127.0.0.1",
                kCFProxyPortNumberKey as String: 7890
            ],
            [
                kCFProxyTypeKey as String: kCFProxyTypeSOCKS as String,
                kCFProxyHostNameKey as String: "127.0.0.1",
                kCFProxyPortNumberKey as String: NSNumber(value: 7890)
            ],
            [
                kCFProxyTypeKey as String: kCFProxyTypeHTTPS as String,
                kCFProxyHostNameKey as String: "127.0.0.1",
                kCFProxyPortNumberKey as String: 7890
            ]
        ]
        XCTAssertEqual(
            UpdateDownloadPlan.routes(from: proxies),
            [
                .httpProxy(host: "127.0.0.1", port: 7890),
                .socksProxy(host: "127.0.0.1", port: 7890),
                .direct
            ]
        )
        XCTAssertEqual(
            UpdateDownloadPlan.routes(from: [[kCFProxyTypeKey as String: kCFProxyTypeNone as String]]),
            [.direct]
        )
        XCTAssertEqual(UpdateDownloadPlan.routes(from: []), [.direct])
        XCTAssertFalse(UpdateDownloadPlan.acceptsReleaseURL(URL(string: "http://github.com/a")))
        XCTAssertFalse(UpdateDownloadPlan.acceptsReleaseURL(URL(string: "https://example.com/a")))
        XCTAssertTrue(UpdateDownloadPlan.acceptsReleaseURL(URL(string: "https://release-assets.githubusercontent.com/a")))
        XCTAssertTrue(UpdateDownloadPlan.acceptsReleaseURL(URL(string: "https://github.com/hedon954/folio/releases/download/v1/App.dmg")))
    }
}
