import SwiftUI
import WellnessModels
import WellnessServices

/// Applies the saved theme and accent colour to everything below it. Attached
/// once at the app root (`AppShell`); reading `@AppStorage` here makes the change
/// live the moment Appearance is edited (GAP-3, UI-5).
struct AppearanceModifier: ViewModifier {
    @AppStorage("appearance_mode") private var appearanceRaw = "system"
    @AppStorage("accentColorHex") private var accentColorHex = "007AFF"
    @AppStorage(Preferences.themePresetKey) private var themePresetId = ThemePreset.classicId
    @AppStorage(Preferences.themeCustomPaletteKey) private var customPaletteJSON = ""
    @Environment(\.proFeatures) private var proFeatures

    private var theme: WellnessTheme {
        let palette: ThemePalette
        let themePresetId = proFeatures.effectiveThemePresetId(themePresetId)
        if themePresetId == ThemePreset.customId, let custom = ThemePalette.decoded(customPaletteJSON) {
            palette = custom
        } else {
            palette = ThemePreset.preset(id: themePresetId)?.palette ?? .systemDefault
        }
        return WellnessTheme(palette: palette, quickAccentHex: accentColorHex)
    }

    func body(content: Content) -> some View {
        let theme = theme
        content
            .preferredColorScheme(AppearanceSettings.colorScheme(for: appearanceRaw))
            .tint(theme.accent)
            .environment(\.wellnessTheme, theme)
    }
}

enum AppearanceSettings {
    /// nil = follow the system.
    static func colorScheme(for raw: String) -> ColorScheme? {
        switch raw {
        case "light": .light
        case "dark":  .dark
        default:      nil
        }
    }
}

extension Color {
    /// "RRGGBB" (optionally "#"-prefixed). Malformed input falls back to the
    /// system blue rather than black.
    init(hex: String) {
        var text = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        var value: UInt64 = 0
        guard text.count == 6, Scanner(string: text).scanHexInt64(&value) else {
            self = .blue
            return
        }
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

public struct AppearanceSettingsScreen: View {
    @AppStorage("appearance_mode") private var appearanceRaw = "system"
    @AppStorage("accentColorHex") private var accentColorHex = "007AFF"
    @AppStorage(Preferences.themePresetKey) private var themePresetId = ThemePreset.classicId
    @AppStorage(Preferences.themeCustomPaletteKey) private var customPaletteJSON = ""
    @Environment(\.proFeatures) private var proFeatures

    /// The quick accent only applies to Classic; every other theme brings its own.
    private var themeHasOwnAccent: Bool {
        let themePresetId = proFeatures.effectiveThemePresetId(themePresetId)
        let palette = themePresetId == ThemePreset.customId
            ? ThemePalette.decoded(customPaletteJSON) ?? .systemDefault
            : ThemePreset.preset(id: themePresetId)?.palette ?? .systemDefault
        return palette.light[.accent] != nil || palette.dark[.accent] != nil
    }

    private var themeNameKey: String {
        let themePresetId = proFeatures.effectiveThemePresetId(themePresetId)
        return themePresetId == ThemePreset.customId
            ? "themePresetCustom"
            : ThemePreset.preset(id: themePresetId)?.nameKey ?? "themePresetClassic"
    }

    private let accentOptions: [(String, Color)] = [
        ("007AFF", .blue),
        ("34C759", .green),
        ("FF9500", .orange),
        ("FF2D55", .pink),
        ("AF52DE", .purple),
        ("FF3B30", .red),
        ("5AC8FA", .cyan),
        ("FFD60A", .yellow),
    ]

    public init() {}

    public var body: some View {
        Form {
            Section {
                Picker(selection: $appearanceRaw) {
                    Text("themeSystem", bundle: .module).tag("system")
                    Text("themeLight", bundle: .module).tag("light")
                    Text("themeDark", bundle: .module).tag("dark")
                } label: {
                    Text("themeSection", bundle: .module)
                }
                .pickerStyle(.segmented)
                Text("systemAppearanceNote", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Text("themeSection", bundle: .module)
            }

            Section {
                NavigationLink(value: AppRoute.settingsAdvancedTheme) {
                    LabeledContent {
                        Text(LocalizedStringKey(themeNameKey), bundle: .module)
                    } label: {
                        // Without the Pro editor the screen only picks a preset theme.
                        Label {
                            Text(proFeatures.themeEditor ? "advancedTheme" : "themePresetsTitle", bundle: .module)
                        } icon: { Image(systemName: "paintpalette") }
                    }
                }
                .accessibilityIdentifier("settings.advancedTheme")
            } footer: {
                Text(proFeatures.themeEditor ? "advancedThemeFooter" : "themePresetsFooter", bundle: .module)
            }

            if !themeHasOwnAccent {
            Section {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 16) {
                    ForEach(accentOptions, id: \.0) { hex, color in
                        Button {
                            accentColorHex = hex
                        } label: {
                            Circle()
                                .fill(color)
                                .frame(width: 44, height: 44)
                                .overlay {
                                    if accentColorHex == hex {
                                        Image(systemName: "checkmark")
                                            .font(.body.bold())
                                            .foregroundStyle(.white)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(hex))
                        .accessibilityAddTraits(accentColorHex == hex ? .isSelected : [])
                    }
                }
                .padding(.vertical, 8)
            } header: {
                Text("accentColor", bundle: .module)
            }
            }
        }
        .navigationTitle(Text("appearance", bundle: .module))
    }
}
