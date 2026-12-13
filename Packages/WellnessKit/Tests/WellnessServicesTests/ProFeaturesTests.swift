import Testing
import WellnessModels
@testable import WellnessServices

@Suite("Pro features — FF hold-backs")
struct ProFeaturesTests {
    @Test("the shipped build hides the theme editor and vitamins & minerals")
    func shippedFlagsAreOff() {
        #expect(!ReleaseScope.proThemeEditor)
        #expect(!ReleaseScope.proMicronutrients)
        #expect(!ReleaseScope.proSmartProgression)
        #expect(ProFeatures.current == ProFeatures(themeEditor: false, micronutrients: false, smartProgression: false))
        #expect(!ProFeatures.current.smartProgression)
        #expect(ProFeatures.allOn.smartProgression)
    }

    @Test("vitamins & minerals shows only when the feature is on and the user switched it on")
    func micronutrientsGate() {
        #expect(ProFeatures.allOn.showsMicronutrients(enabledByUser: true))
        #expect(!ProFeatures.allOn.showsMicronutrients(enabledByUser: false))
        let off = ProFeatures(themeEditor: true, micronutrients: false)
        #expect(!off.showsMicronutrients(enabledByUser: true))
    }

    @Test("a saved custom theme applies only while the editor is available")
    func customThemeFallsBackToClassic() {
        let off = ProFeatures(themeEditor: false, micronutrients: true)
        #expect(off.effectiveThemePresetId(ThemePreset.customId) == ThemePreset.classicId)
        #expect(ProFeatures.allOn.effectiveThemePresetId(ThemePreset.customId) == ThemePreset.customId)
        // The free presets are never touched.
        for preset in ThemePreset.all {
            #expect(off.effectiveThemePresetId(preset.id) == preset.id)
        }
    }
}
