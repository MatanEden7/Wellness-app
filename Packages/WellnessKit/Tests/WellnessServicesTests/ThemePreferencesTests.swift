import Foundation
import Testing
import WellnessModels
@testable import WellnessServices

@Suite("Theme preferences")
struct ThemePreferencesTests {
    private func makePrefs() -> Preferences {
        let name = "theme-prefs-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return Preferences(defaults: d)
    }

    @Test("classic by default; presets and a custom palette resolve; unknown ids fall back")
    func activePalette() {
        let prefs = makePrefs()
        #expect(prefs.activeThemePalette == .systemDefault)
        prefs.themePresetId = "forest"
        #expect(prefs.activeThemePalette == ThemePreset.preset(id: "forest")!.palette)
        var custom = ThemePreset.preset(id: "ocean")!.palette
        custom.light[.accent] = "112233"
        prefs.customThemePalette = custom
        prefs.themePresetId = ThemePreset.customId
        #expect(prefs.activeThemePalette == custom)
        prefs.themePresetId = "no-such-theme"
        #expect(prefs.activeThemePalette == .systemDefault)
    }

    @Test("theme choice and custom colours are backed up and restored")
    func backupRoundTrip() {
        let source = makePrefs()
        source.themePresetId = ThemePreset.customId
        source.customThemePalette = ThemePreset.preset(id: "blossom")!.palette
        let encoded = source.encodeAll()
        #expect(encoded.keys.contains(Preferences.themePresetKey))
        #expect(encoded.keys.contains(Preferences.themeCustomPaletteKey))

        let target = makePrefs()
        target.restoreAll(from: encoded)
        #expect(target.themePresetId == ThemePreset.customId)
        #expect(target.customThemePalette == ThemePreset.preset(id: "blossom")!.palette)
    }
}
