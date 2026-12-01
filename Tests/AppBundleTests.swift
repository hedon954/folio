import XCTest

final class AppBundleTests: XCTestCase {
    func testSystemLanguageResolvesPackagedSettingsAndUpdateMessages() throws {
        let app = Bundle.main
        let fallback = try XCTUnwrap(app.developmentLocalization)
        XCTAssertEqual(fallback, "en")
        let localizations = [fallback] + app.localizations.filter { $0 != fallback }
        for (tag, settings, canceled) in [
            ("en-GB", "Settings", "Update canceled."),
            ("zh-CN", "设置", "已取消更新。"),
            ("zh-TW", "設定", "已取消更新。"),
            ("fr-FR", "Settings", "Update canceled.")
        ] {
            let language = try XCTUnwrap(Bundle.preferredLocalizations(from: localizations, forPreferences: [tag]).first)
            let url = try XCTUnwrap(app.url(forResource: language, withExtension: "lproj"))
            let strings = try XCTUnwrap(Bundle(url: url))
            XCTAssertEqual(strings.localizedString(forKey: "Settings", value: nil, table: nil), settings, tag)
            XCTAssertEqual(strings.localizedString(forKey: "Update canceled.", value: nil, table: nil), canceled, tag)
        }
    }

    func testHostHasConfiguredProductIdentity() throws {
        let bundle = Bundle.main
        XCTAssertEqual(bundle.bundleURL.pathExtension, "app")
        let name = try XCTUnwrap(bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
        XCTAssertFalse(name.isEmpty)
        XCTAssertEqual(bundle.executableURL?.lastPathComponent, name)
        let bundleID = try XCTUnwrap(bundle.bundleIdentifier)
        XCTAssertEqual(Bundle(for: Self.self).bundleIdentifier, bundleID + ".tests")
    }
}
