import Foundation

enum FontPreference {
    static let key = "lastFontFamily"

    static func remembered(defaults: UserDefaults = AppLocations.preferences) -> Int? {
        defaults.object(forKey: key) == nil ? nil : defaults.integer(forKey: key)
    }

    static func remember(_ family: Int, defaults: UserDefaults = AppLocations.preferences) {
        defaults.set(family, forKey: key)
    }
}
