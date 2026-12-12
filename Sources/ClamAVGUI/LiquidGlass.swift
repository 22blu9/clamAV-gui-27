import SwiftUI

// The only addition to the upstream layout: chrome tokens powering the
// macOS 27 Liquid Glass treatment across header, drop target and controls,
// plus the appearance preference surfaced in Settings.

enum AppGlass {
    /// UserDefaults key storing `GlassPreference.rawValue`.
    static let preferenceKey = "glassAppearance"

    /// Shared chrome material used behind the header, drop zone and chips.
    static var glass: Glass { .regular }
}

enum GlassPreference: String, Codable, CaseIterable {
    case system, dark, light

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .dark:   return .dark
        case .light:  return .light
        }
    }

    var label: String {
        switch self {
        case .system: return "System"
        case .dark:   return "Dark"
        case .light:  return "Light"
        }
    }
}
