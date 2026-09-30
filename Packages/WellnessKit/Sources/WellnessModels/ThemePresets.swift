import Foundation

/// A built-in theme. `nameKey` is a WellnessUI String Catalog key.
public struct ThemePreset: Identifiable, Hashable, Sendable {
    /// Presets are grouped by feel, not by who "should" use them: the bright
    /// ones suit kids and teens of any gender, the calm ones suit adults.
    public enum Style: String, CaseIterable, Sendable { case classic, playful, calm }

    public let id: String
    public let nameKey: String
    public let style: Style
    public let palette: ThemePalette

    public static let customId = "custom"
    public static let classicId = "classic"

    public static func preset(id: String) -> ThemePreset? { all.first { $0.id == id } }

    public static let all: [ThemePreset] = [classic] + playful + calm

    /// The original look: every token falls back to the app's built-in colours.
    public static let classic = ThemePreset(
        id: classicId, nameKey: "themePresetClassic", style: .classic, palette: .systemDefault
    )

    // MARK: Bright & playful

    public static let playful: [ThemePreset] = [
        make("ocean", "themePresetOcean", .playful,
             light: ["0070A8", "EAF6FB", "FFFFFF", "E07A2E", "0087B8", "5E60CE", "1B998B", "0070A8", "E07A2E", "9A7B0A"],
             dark:  ["48CAE4", "0B1D2A", "12303F", "F4A261", "48CAE4", "9D8DF1", "4FD1C5", "48CAE4", "F4A261", "E9C46A"]),
        make("blossom", "themePresetBlossom", .playful,
             light: ["C2185B", "FFF0F6", "FFFFFF", "E8637A", "C2185B", "8E5BD8", "D97706", "C2185B", "C76A00", "9A7B0A"],
             dark:  ["FF7EB6", "2A0F1E", "3D1A2E", "FF8FAB", "FF7EB6", "C3A6FF", "FBBF24", "FF7EB6", "FFB347", "F7D060"]),
        make("lavender", "themePresetLavender", .playful,
             light: ["6A4BC8", "F4F0FF", "FFFFFF", "C4573D", "6A4BC8", "4F5BD5", "2A9D8F", "6A4BC8", "C4573D", "9A7B0A"],
             dark:  ["B39DFF", "17122B", "251E40", "F4A582", "B39DFF", "8C9BFF", "5FD3C4", "B39DFF", "F2A65A", "E9C46A"]),
        make("sunny", "themePresetSunny", .playful,
             light: ["B85C00", "FFF8E6", "FFFFFF", "E07000", "1F8A7E", "5B54E0", "B85C00", "1F8A7E", "E07000", "9A7410"],
             dark:  ["FFB347", "241A05", "3A2A0A", "FFB347", "4CC9B0", "9D97FF", "FFD166", "4CC9B0", "FFB347", "FCD581"]),
    ]

    // MARK: Calm & classic

    public static let calm: [ThemePreset] = [
        make("forest", "themePresetForest", .calm,
             light: ["2D6A4F", "F1F5F0", "FFFFFF", "BC6C25", "2D6A4F", "3D5A80", "52796F", "2D6A4F", "BC6C25", "B08900"],
             dark:  ["74C69D", "0F1A14", "1B2B22", "DDA15E", "74C69D", "98C1D9", "95D5B2", "74C69D", "DDA15E", "E9C46A"]),
        make("graphite", "themePresetGraphite", .calm,
             light: ["3A3F47", "F2F3F5", "FFFFFF", "8A6F4E", "4A5A6A", "5C5470", "3F6F6A", "4A5A6A", "8A6F4E", "9C8651"],
             dark:  ["C9CED6", "121416", "1E2226", "C2A27C", "9AA7B4", "A99CC4", "8FBDB6", "9AA7B4", "C2A27C", "D1BD86"]),
        make("midnightGold", "themePresetMidnightGold", .calm,
             light: ["8A6700", "F7F3E8", "FFFFFF", "B5651D", "1F3A5F", "4B3F72", "2F6B5E", "1F3A5F", "B5651D", "8A6700"],
             dark:  ["D4AF37", "0B1020", "161D33", "E0A96D", "D4AF37", "9FA8DA", "7FC8B5", "E6C766", "E0A96D", "D4AF37"]),
        make("sand", "themePresetSand", .calm,
             light: ["8A5A3C", "F8F4EE", "FFFFFF", "B96A4B", "6B705C", "7A6C9D", "5E7D6E", "6B705C", "B96A4B", "A8875E"],
             dark:  ["DDB892", "1C1814", "2A241E", "E3A587", "B7B7A4", "B8A9D9", "A3C4B5", "B7B7A4", "E3A587", "DDBEA9"]),
    ]

    /// Token order for the hex arrays above.
    private static let order: [ThemeToken] = [
        .accent, .background, .surface, .nutrition, .workout, .sleep, .weight, .protein, .carbs, .fat,
    ]

    private static func make(
        _ id: String, _ nameKey: String, _ style: Style, light: [String], dark: [String]
    ) -> ThemePreset {
        precondition(light.count == order.count && dark.count == order.count, "preset \(id) is incomplete")
        func colors(_ hex: [String]) -> ThemeColors {
            ThemeColors(Dictionary(uniqueKeysWithValues: zip(order, hex)))
        }
        return ThemePreset(
            id: id, nameKey: nameKey, style: style,
            palette: ThemePalette(light: colors(light), dark: colors(dark))
        )
    }
}
