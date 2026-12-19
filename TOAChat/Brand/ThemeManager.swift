import SwiftUI

enum ThemeMode: String, CaseIterable, Sendable {
    case system, ivory, charcoal
}

enum ThemeManager {
    static let storageKey = "themeMode"
    static func mode(from raw: String?) -> ThemeMode {
        guard let raw, let mode = ThemeMode(rawValue: raw) else { return .system }
        return mode
    }
    static func current(defaults: UserDefaults = .standard) -> ThemeMode {
        mode(from: defaults.string(forKey: storageKey))
    }
}

struct ToaThemeModifier: ViewModifier {
    let mode: ThemeMode
    @ViewBuilder func body(content: Content) -> some View {
        switch mode {
        case .system:
            content.preferredColorScheme(nil).toaDark(.charcoal)
        case .ivory:
            content.preferredColorScheme(.light)
        case .charcoal:
            content.preferredColorScheme(.dark).toaDark(.charcoal)
        }
    }
}

extension View {
    func toaTheme(_ mode: ThemeMode) -> some View { modifier(ToaThemeModifier(mode: mode)) }
}
