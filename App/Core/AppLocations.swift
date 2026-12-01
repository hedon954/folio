import Foundation

enum AppLocations {
    static var supportRoot: URL {
        if let override = ProcessInfo.processInfo.environment["FOLIO_SUPPORT_ROOT"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Folio", isDirectory: true)
    }

    static var libraryFile: URL {
        supportRoot.appendingPathComponent("library.excalidrawlib")
    }

    static var preferences: UserDefaults {
        if let name = ProcessInfo.processInfo.environment["FOLIO_DEFAULTS_SUITE"], !name.isEmpty {
            return UserDefaults(suiteName: name) ?? .standard
        }
        return .standard
    }
}
