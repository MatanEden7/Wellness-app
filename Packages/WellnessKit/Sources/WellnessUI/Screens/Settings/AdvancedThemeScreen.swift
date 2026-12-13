import SwiftUI
import WellnessModels
import WellnessServices

/// Advanced Theme: pick a built-in palette or edit every themed colour, separately
/// for light and dark appearance. Editing any colour switches to a "Custom" theme
/// seeded from whatever was active, so presets themselves never change.
///
/// The colour editor is a Pro feature (`ReleaseScope.proThemeEditor`): without it the
/// screen shows the preview and the preset themes only.
public struct AdvancedThemeScreen: View {
    @Environment(\.proFeatures) private var proFeatures
    @AppStorage(Preferences.themePresetKey) private var presetId = ThemePreset.classicId
    @AppStorage(Preferences.themeCustomPaletteKey) private var customJSON = ""
    @Environment(\.colorScheme) private var systemScheme
    @State private var editingDark = false
    @State private var confirmDiscard = false

    public init() {}

    private var customPalette: ThemePalette? { ThemePalette.decoded(customJSON) }

    private var activePalette: ThemePalette {
        let presetId = proFeatures.effectiveThemePresetId(presetId)
        if presetId == ThemePreset.customId, let custom = customPalette { return custom }
        return ThemePreset.preset(id: presetId)?.palette ?? .systemDefault
    }

    public var body: some View {
        Form {
            Section {
                ThemePreview(colors: activePalette.colors(dark: editingDark), dark: editingDark)
                    .listRowInsets(EdgeInsets())
            }

            presetSection(.classic, header: "themeGroupClassic")
            presetSection(.playful, header: "themeGroupPlayful", footer: "themeGroupPlayfulFooter")
            presetSection(.calm, header: "themeGroupCalm", footer: "themeGroupCalmFooter")
            if proFeatures.themeEditor {
                editorSections
            } else if proFeatures.isLocked(.themeEditor) {
                Section {
                    ProLockedEntry(feature: .themeEditor) {
                        Label(String(localized: "proFeatureThemeEditor", bundle: .module), systemImage: "paintpalette")
                    }
                }
            }
        }
        .navigationTitle(Text(proFeatures.themeEditor ? "advancedTheme" : "themePresetsTitle", bundle: .module))
        .onAppear { editingDark = systemScheme == .dark }
        .confirmationDialog(
            Text("themeDiscardCustomQuestion", bundle: .module),
            isPresented: $confirmDiscard, titleVisibility: .visible
        ) {
            Button(role: .destructive) {
                customJSON = ""
                if presetId == ThemePreset.customId { presetId = ThemePreset.classicId }
            } label: {
                Text("themeDiscardCustom", bundle: .module)
            }
        }
    }

    /// The Custom theme and the per-colour editor (Pro).
    @ViewBuilder
    private var editorSections: some View {
            if customPalette != nil {
                Section {
                    presetRow(
                        id: ThemePreset.customId, nameKey: "themePresetCustom",
                        palette: customPalette ?? .systemDefault
                    )
                    Button(role: .destructive) { confirmDiscard = true } label: {
                        Text("themeDiscardCustom", bundle: .module)
                    }
                } header: {
                    Text("themeGroupCustom", bundle: .module)
                }
            }

            Section {
                Picker(selection: $editingDark) {
                    Text("themeLight", bundle: .module).tag(false)
                    Text("themeDark", bundle: .module).tag(true)
                } label: {
                    Text("themeEditingMode", bundle: .module)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("theme.editingMode")
            } header: {
                Text("themeCustomize", bundle: .module)
            } footer: {
                Text("themeCustomizeFooter", bundle: .module)
            }

            ForEach(ThemeToken.Group.allCases, id: \.self) { group in
                Section {
                    ForEach(ThemeToken.allCases.filter { $0.group == group }, id: \.self) { token in
                        ColorPicker(selection: binding(for: token), supportsOpacity: false) {
                            Text(LocalizedStringKey(token.labelKey), bundle: .module)
                        }
                        .accessibilityIdentifier("theme.color.\(token.rawValue)")
                    }
                } header: {
                    Text(LocalizedStringKey(group.headerKey), bundle: .module)
                }
            }

            let issues = ThemeReadability.issues(in: activePalette.colors(dark: editingDark), dark: editingDark)
            if !issues.isEmpty {
                Section {
                    ForEach(issues, id: \.self) { issue in
                        Label {
                            Text(LocalizedStringKey(issue.messageKey), bundle: .module)
                        } icon: {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        }
                    }
                } header: {
                    Text("themeReadability", bundle: .module)
                }
            }
    }

    // MARK: - Presets

    @ViewBuilder
    private func presetSection(_ style: ThemePreset.Style, header: LocalizedStringKey, footer: LocalizedStringKey? = nil) -> some View {
        Section {
            ForEach(ThemePreset.all.filter { $0.style == style }) { preset in
                presetRow(id: preset.id, nameKey: preset.nameKey, palette: preset.palette)
            }
        } header: {
            Text(header, bundle: .module)
        } footer: {
            if let footer { Text(footer, bundle: .module) }
        }
    }

    private func presetRow(id: String, nameKey: String, palette: ThemePalette) -> some View {
        Button {
            presetId = id
        } label: {
            HStack(spacing: 12) {
                PaletteSwatch(palette: palette, dark: editingDark)
                Text(LocalizedStringKey(nameKey), bundle: .module)
                    .foregroundStyle(.primary)
                Spacer()
                if proFeatures.effectiveThemePresetId(presetId) == id {
                    Image(systemName: "checkmark").foregroundStyle(.tint)
                }
            }
        }
        .accessibilityIdentifier("theme.preset.\(id)")
        .accessibilityAddTraits(presetId == id ? .isSelected : [])
    }

    // MARK: - Editing

    private func binding(for token: ThemeToken) -> Binding<Color> {
        Binding(
            get: {
                let colors = activePalette.colors(dark: editingDark)
                return colors[token].map { Color(hex: $0) } ?? token.classicColor
            },
            set: { newColor in
                guard let hex = newColor.hexString(dark: editingDark) else { return }
                // Editing forks the active theme into Custom; presets stay untouched.
                var palette = activePalette
                if editingDark { palette.dark[token] = hex } else { palette.light[token] = hex }
                customJSON = palette.encoded() ?? ""
                presetId = ThemePreset.customId
            }
        )
    }
}

// MARK: - Pieces

/// Four dots summarising a palette: background, accent, and two category colours.
private struct PaletteSwatch: View {
    let palette: ThemePalette
    let dark: Bool

    var body: some View {
        let c = palette.colors(dark: dark)
        let tokens: [ThemeToken] = [.background, .accent, .nutrition, .workout]
        HStack(spacing: -6) {
            ForEach(tokens, id: \.self) { token in
                Circle()
                    .fill(c[token].map { Color(hex: $0) } ?? token.classicColor)
                    .frame(width: 22, height: 22)
                    .overlay(Circle().stroke(.separator, lineWidth: 1))
            }
        }
        .accessibilityHidden(true)
    }
}

/// A miniature screen rendered with the palette being edited, in the mode being
/// edited, so dark colours can be judged while the phone is in light mode.
private struct ThemePreview: View {
    let colors: ThemeColors
    let dark: Bool

    private func c(_ token: ThemeToken) -> Color { colors[token].map { Color(hex: $0) } ?? token.classicColor }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text("themePreviewTitle", bundle: .module).font(.headline)
                HStack(spacing: 8) {
                    chip("macroP", .protein)
                    chip("macroC", .carbs)
                    chip("macroF", .fat)
                }
                HStack(spacing: 14) {
                    Label { Text("mealsTab", bundle: .module) } icon: { Image(systemName: "fork.knife").foregroundStyle(c(.nutrition)) }
                    Label { Text("workoutsTab", bundle: .module) } icon: { Image(systemName: "dumbbell").foregroundStyle(c(.workout)) }
                    Label { Text("sleepTab", bundle: .module) } icon: { Image(systemName: "moon.zzz").foregroundStyle(c(.sleep)) }
                }
                .font(.caption)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(colors[.surface].map { AnyShapeStyle(Color(hex: $0)) } ?? AnyShapeStyle(.fill.tertiary),
                        in: RoundedRectangle(cornerRadius: 12))

            Text("themePreviewButton", bundle: .module)
                .font(.subheadline.bold())
                .foregroundStyle(.white)
                .padding(.horizontal, 16).padding(.vertical, 8)
                .background(colors[.accent].map { Color(hex: $0) } ?? Color.accentColor, in: Capsule())
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(colors[.background].map { Color(hex: $0) } ?? Color(white: dark ? 0 : 0.95))
        .environment(\.colorScheme, dark ? .dark : .light)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("themePreviewA11y", bundle: .module))
    }

    private func chip(_ key: LocalizedStringKey, _ token: ThemeToken) -> some View {
        Text(key, bundle: .module)
            .font(.caption.bold())
            .padding(.horizontal, 8).padding(.vertical, 3)
            .foregroundStyle(c(token))
            .background(c(token).opacity(0.15), in: Capsule())
    }
}

// MARK: - Token presentation

extension ThemeToken {
    var labelKey: String {
        switch self {
        case .accent: "themeTokenAccent"
        case .background: "themeTokenBackground"
        case .surface: "themeTokenSurface"
        case .nutrition: "themeTokenNutrition"
        case .workout: "themeTokenWorkout"
        case .sleep: "themeTokenSleep"
        case .weight: "themeTokenWeight"
        case .protein: "protein"
        case .carbs: "carbs"
        case .fat: "fat"
        }
    }

    /// The colour this token had before theming — what Classic shows.
    var classicColor: Color {
        switch self {
        case .accent: .accentColor
        case .background: Color.secondary.opacity(0.08)
        case .surface: Color.secondary.opacity(0.15)
        case .nutrition: .orange
        case .workout: .blue
        case .sleep: .purple
        case .weight: .teal
        case .protein: .blue
        case .carbs: .orange
        case .fat: .yellow
        }
    }
}

extension ThemeToken.Group {
    var headerKey: String {
        switch self {
        case .base: "themeGroupBase"
        case .categories: "themeGroupCategories"
        case .macros: "themeGroupMacros"
        }
    }
}

extension ThemeReadability.Issue {
    var messageKey: String {
        switch self {
        case .textOnBackground: "themeIssueTextOnBackground"
        case .textOnSurface: "themeIssueTextOnSurface"
        case .accentOnBackground: "themeIssueAccentOnBackground"
        }
    }
}
