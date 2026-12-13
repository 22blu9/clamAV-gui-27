import SwiftUI

// macOS 27 Liquid Glass tokens PLUS availability bridges so the same binary
// runs on macOS 15+ (classic materials below 26, real glass above).

enum AppGlass {
    /// UserDefaults key storing `GlassPreference.rawValue`.
    static let preferenceKey = "glassAppearance"

    /// True on releases carrying the glass rendering stack.
    static var supportsGlass: Bool {
        ProcessInfo.processInfo.isOperatingSystemAtLeast(
            OperatingSystemVersion(majorVersion: 26, minorVersion: 0, patchVersion: 0))
    }

    /// Raw material handle — reference ONLY from 26-gated contexts.
    @available(macOS 26, *)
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

// MARK: - Call-site compatibility shims (use these instead of raw glass APIs)

extension View {
    /// Header / drop-zone surfaces: glass panel on 26+, material-backed panel below.
    @ViewBuilder
    func glassPanel(cornerRadius: CGFloat) -> some View {
        if #available(macOS 26, *) {
            self.glassEffect(AppGlass.glass, in: .rect(cornerRadius: cornerRadius))
        } else {
            self.background(.regularMaterial,
                            in: RoundedRectangle(cornerRadius: cornerRadius))
        }
    }

    /// Small floating chips (freshclam result pill).
    @ViewBuilder
    func glassChip() -> some View {
        if #available(macOS 26, *) {
            self.glassEffect()
        } else {
            self.background(.quaternary, in: Capsule())
                .padding(.vertical, -4)
        }
    }

    /// Buttons: glass styles on 26+, standard bordered styles below.
    @ViewBuilder
    func adaptiveGlassButton(prominent: Bool = false) -> some View {
        if #available(macOS 26, *) {
            if prominent { self.buttonStyle(.glassProminent) }
            else         { self.buttonStyle(.glass) }
        } else {
            if prominent { self.buttonStyle(.borderedProminent) }
            else         { self.buttonStyle(.bordered) }
        }
    }
}

/// Optical grouping wrapper; passthrough below 26.
@ViewBuilder
func glassGroup<V: View>(spacing: CGFloat,
                         _ content: () -> V) -> some View {
    if #available(macOS 26, *) {
        GlassEffectContainer(spacing: spacing, content: content)
    } else {
        content()
    }
}

extension View {
    /// SF Symbol breathing; inert below 26 so images render untouched.
    @ViewBuilder
    func adaptiveBreathe(isActive: Bool) -> some View {
        if #available(macOS 26, *) {
            self.symbolEffect(.breathe, options: .repeating, isActive: isActive)
        } else {
            self
        }
    }
}
