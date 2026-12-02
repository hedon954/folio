import Foundation

enum CanvasLanguage {
    static var current: String {
        Bundle.main.preferredLocalizations.first ?? "en"
    }
}
