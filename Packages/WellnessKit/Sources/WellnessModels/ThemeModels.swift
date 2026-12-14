import Foundation

/// One editable colour in the Advanced Theme. Base tokens colour the chrome;
/// category and macro tokens replace the colours that used to be hardcoded per
/// screen (which also disagreed — carbs were orange on some screens, green on others).
public enum ThemeToken: String, CaseIterable, Codable, Sendable {
    case accent, background, surface
    case nutrition, workout, sleep, weight
    case protein, carbs, fat

    public enum Group: String, CaseIterable, Sendable { case base, categories, macros }

    public var group: Group {
        switch self {
        case .accent, .background, .surface: .base
        case .nutrition, .workout, .sleep, .weight: .categories
        case .protein, .carbs, .fat: .macros
        }
    }
}

/// Hex colours ("RRGGBB") for one appearance. A missing token means "use the
/// app's built-in default" — that is how the Classic theme reproduces the
/// original look exactly.
public struct ThemeColors: Codable, Hashable, Sendable {
    public var hex: [String: String]

    public init(_ hex: [ThemeToken: String] = [:]) {
        self.hex = Dictionary(uniqueKeysWithValues: hex.map { ($0.key.rawValue, $0.value) })
    }

    public subscript(token: ThemeToken) -> String? {
        get { hex[token.rawValue].flatMap(ThemeHex.normalized) }
        set { hex[token.rawValue] = newValue.flatMap(ThemeHex.normalized) }
    }
}

/// A light + dark pair. Every theme defines both, so switching the system
/// appearance never falls back to an unrelated palette.
public struct ThemePalette: Codable, Hashable, Sendable {
    public var light: ThemeColors
    public var dark: ThemeColors

    public init(light: ThemeColors, dark: ThemeColors) {
        self.light = light
        self.dark = dark
    }

    public static let systemDefault = ThemePalette(light: ThemeColors(), dark: ThemeColors())

    public func colors(dark isDark: Bool) -> ThemeColors { isDark ? dark : light }

    public func encoded() -> String? {
        (try? JSONEncoder().encode(self)).flatMap { String(data: $0, encoding: .utf8) }
    }

    public static func decoded(_ text: String?) -> ThemePalette? {
        guard let data = text?.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(ThemePalette.self, from: data)
    }
}

// MARK: - Hex + contrast

public enum ThemeHex {
    /// Upper-case "RRGGBB", or nil when the input isn't a 6-digit hex colour.
    public static func normalized(_ raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, text.allSatisfy(\.isHexDigit) else { return nil }
        return text
    }

    public static func rgb(_ hex: String) -> (r: Double, g: Double, b: Double)? {
        guard let text = normalized(hex), let value = UInt32(text, radix: 16) else { return nil }
        return (Double((value >> 16) & 0xFF) / 255, Double((value >> 8) & 0xFF) / 255, Double(value & 0xFF) / 255)
    }

    public static func hex(r: Double, g: Double, b: Double) -> String {
        func byte(_ v: Double) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "%02X%02X%02X", byte(r), byte(g), byte(b))
    }

    /// WCAG 2.x relative luminance.
    public static func luminance(_ hex: String) -> Double? {
        guard let (r, g, b) = rgb(hex) else { return nil }
        func lin(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    /// WCAG contrast ratio, 1...21.
    public static func contrast(_ a: String, _ b: String) -> Double? {
        guard let la = luminance(a), let lb = luminance(b) else { return nil }
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }
}

/// Readability checks for a theme. Body text stays the system label colour
/// (black in light, white in dark), so the background and cards must contrast
/// with that; the accent must stand out from the background it's drawn on.
public enum ThemeReadability {
    public static let minimumTextContrast = 4.5   // WCAG AA, body text
    public static let minimumAccentContrast = 3.0 // WCAG AA, UI components / large text

    public enum Issue: Hashable, Sendable {
        case textOnBackground(Double)
        case textOnSurface(Double)
        case accentOnBackground(Double)
    }

    /// Text colours for a card or widget drawn on `surface` (a theme's own surface,
    /// which can be any colour the user picks): black or white, whichever reads better,
    /// and a softer second colour — the first blended toward the surface no further
    /// than keeps it at `minimumTextContrast`. Both reach 4.5:1 on every surface (the
    /// better of black and white always reaches it).
    public static func text(onSurface surface: String) -> (primary: String, secondary: String)? {
        guard let bg = ThemeHex.rgb(surface), let surfaceHex = ThemeHex.normalized(surface) else { return nil }
        let black = ThemeHex.contrast("000000", surfaceHex) ?? 0
        let white = ThemeHex.contrast("FFFFFF", surfaceHex) ?? 0
        let primary = black >= white ? "000000" : "FFFFFF"
        let p: Double = primary == "FFFFFF" ? 1 : 0
        // From 60% (the system's second level) up, until it reads at 4.5:1.
        var secondary = primary
        for step in stride(from: 0.6, through: 1.0, by: 0.02) {
            let hex = ThemeHex.hex(r: step * p + (1 - step) * bg.r,
                                   g: step * p + (1 - step) * bg.g,
                                   b: step * p + (1 - step) * bg.b)
            if let c = ThemeHex.contrast(hex, surfaceHex), c >= minimumTextContrast {
                secondary = hex
                break
            }
        }
        return (primary, secondary)
    }

    public static func issues(in colors: ThemeColors, dark: Bool) -> [Issue] {
        let label = dark ? "FFFFFF" : "000000"
        var found: [Issue] = []
        if let bg = colors[.background], let c = ThemeHex.contrast(bg, label), c < minimumTextContrast {
            found.append(.textOnBackground(c))
        }
        if let surface = colors[.surface], let c = ThemeHex.contrast(surface, label), c < minimumTextContrast {
            found.append(.textOnSurface(c))
        }
        if let accent = colors[.accent], let bg = colors[.background],
           let c = ThemeHex.contrast(accent, bg), c < minimumAccentContrast {
            found.append(.accentOnBackground(c))
        }
        return found
    }
}
