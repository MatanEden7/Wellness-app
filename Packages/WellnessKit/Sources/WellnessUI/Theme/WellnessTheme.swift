import SwiftUI
import WellnessModels
import WellnessWidgetsUI
#if canImport(UIKit)
import UIKit
#endif

/// The resolved Advanced Theme. Colours are dynamic (light/dark resolved by the
/// system), so nothing here needs to know the current colour scheme. A token the
/// palette leaves empty falls back to the colour the app always used, which keeps
/// the Classic theme identical to the original look.
struct WellnessTheme {
    var palette: ThemePalette = .systemDefault
    /// Accent from the quick picker on the Appearance screen; used only when the
    /// theme doesn't define its own accent (i.e. Classic).
    var quickAccentHex: String = "007AFF"

    var accent: Color { color(.accent) ?? Color(hex: quickAccentHex) }
    /// nil = the system's grouped background (no override).
    var background: Color? { color(.background) }
    var surface: AnyShapeStyle { surface(or: .fill.tertiary) }
    /// Card background; `fallback` is what that particular card used before theming.
    func surface<S: ShapeStyle>(or fallback: S) -> AnyShapeStyle {
        color(.surface).map { AnyShapeStyle($0) } ?? AnyShapeStyle(fallback)
    }

    /// The theme's own surface as hex, light and dark; nil = the system's (Classic).
    /// Cards and widgets on it pick their text colours from it (`themeSurfaceText`).
    var surfaceHex: ThemeSurfaceHex? {
        let light = palette.light[.surface], dark = palette.dark[.surface]
        return light == nil && dark == nil ? nil : ThemeSurfaceHex(light: light, dark: dark)
    }

    var nutrition: Color { color(.nutrition) ?? .orange }
    var workout: Color { color(.workout) ?? .blue }
    var sleep: Color { color(.sleep) ?? .purple }
    var weight: Color { color(.weight) ?? .teal }
    var protein: Color { color(.protein) ?? .blue }
    var carbs: Color { color(.carbs) ?? .orange }
    var fat: Color { color(.fat) ?? .yellow }

    func color(for type: EventType) -> Color {
        switch type {
        case .meal: nutrition
        case .workout: workout
        case .sleep: sleep
        }
    }

    private func color(_ token: ThemeToken) -> Color? {
        let light = palette.light[token], dark = palette.dark[token]
        guard let lightHex = light ?? dark, let darkHex = dark ?? light else { return nil }
        return Color.dynamic(light: lightHex, dark: darkHex)
    }
}

extension Color {
    static func dynamic(light: String, dark: String) -> Color {
        #if canImport(UIKit)
        let l = UIColor(Color(hex: light)), d = UIColor(Color(hex: dark))
        return Color(UIColor { $0.userInterfaceStyle == .dark ? d : l })
        #else
        return Color(hex: light)
        #endif
    }

    /// "RRGGBB" for a colour picked in a `ColorPicker`, resolved for the given scheme.
    func hexString(dark: Bool) -> String? {
        #if canImport(UIKit)
        let traits = UITraitCollection(userInterfaceStyle: dark ? .dark : .light)
        let resolved = UIColor(self).resolvedColor(with: traits)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard resolved.getRed(&r, green: &g, blue: &b, alpha: &a) else { return nil }
        return ThemeHex.hex(r: Double(r), g: Double(g), b: Double(b))
        #else
        return nil
        #endif
    }
}

private struct WellnessThemeKey: EnvironmentKey {
    static let defaultValue = WellnessTheme()
}

extension EnvironmentValues {
    var wellnessTheme: WellnessTheme {
        get { self[WellnessThemeKey.self] }
        set { self[WellnessThemeKey.self] = newValue }
    }
}

/// Paints the theme background behind a screen. A no-op for themes without a
/// background (Classic), so those screens render exactly as before.
struct ThemedScreenModifier: ViewModifier {
    @Environment(\.wellnessTheme) private var theme

    func body(content: Content) -> some View {
        if let background = theme.background {
            content
                .scrollContentBackground(.hidden)
                .background(background.ignoresSafeArea())
        } else {
            content
        }
    }
}

extension View {
    func themedScreen() -> some View { modifier(ThemedScreenModifier()) }
}
