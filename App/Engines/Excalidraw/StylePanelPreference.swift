import Foundation

enum StylePanelPreference {
    static let key = "stylePanelCollapsed"

    static func collapsed(defaults: UserDefaults = AppLocations.preferences) -> Bool {
        defaults.bool(forKey: key)
    }

    static func remember(_ collapsed: Bool, defaults: UserDefaults = AppLocations.preferences) {
        defaults.set(collapsed, forKey: key)
    }
}
