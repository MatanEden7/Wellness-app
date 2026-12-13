import Testing
import WellnessModels
@testable import WellnessServices

@Suite("Pro features — FF hold-backs")
struct ProFeaturesTests {
    @Test("the shipped build hides the theme editor, vitamins & minerals and deep insights")
    func shippedFlagsAreOff() {
        #expect(!ReleaseScope.proThemeEditor)
        #expect(!ReleaseScope.proMicronutrients)
        #expect(!ReleaseScope.proSmartProgression)
        #expect(!ReleaseScope.proDeepInsights)
        #expect(!ReleaseScope.proFasting)
        #expect(!ReleaseScope.proMeasurements)
        #expect(!ProFeatures.current.fasting && !ProFeatures.current.measurements)
        #expect(ProFeatures.allOn.fasting && ProFeatures.allOn.measurements)
        #expect(ProFeatures.current == ProFeatures(themeEditor: false, micronutrients: false, smartProgression: false, deepInsights: false))
        #expect(!ProFeatures.current.smartProgression)
        #expect(ProFeatures.allOn.smartProgression)
        #expect(ProFeatures.allOn.deepInsights)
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

    @Test("the subscription is parked: the shipped build has no paywall")
    func subscriptionIsOff() {
        #expect(!ReleaseScope.proSubscription)
        #expect(ProFeatures.current.locked.isEmpty)
    }

    @Test("subscription off: each flag alone decides, nothing is locked")
    func subscriptionOffFollowsFlags() {
        let flags: Set<ProFeature> = [.micronutrients]
        for hasPro in [false, true] {
            let f = ProFeatures.resolved(hasPro: hasPro, subscriptionEnabled: false, flags: flags)
            #expect(f == ProFeatures(themeEditor: false, micronutrients: true))
        }
    }

    @Test("subscription on: a flagged feature is unlocked with Pro and locked without it")
    func subscriptionOnCombinesFlagAndEntitlement() {
        let flags: Set<ProFeature> = [.micronutrients]
        let free = ProFeatures.resolved(hasPro: false, subscriptionEnabled: true, flags: flags)
        #expect(!free.micronutrients && free.isLocked(.micronutrients))
        #expect(!free.isLocked(.themeEditor), "a feature whose flag is off is not even offered")
        #expect(free.offered == [.micronutrients])

        let pro = ProFeatures.resolved(hasPro: true, subscriptionEnabled: true, flags: flags)
        #expect(pro.micronutrients && pro.locked.isEmpty)
        #expect(!pro.themeEditor, "Pro never turns on a feature whose flag is off")
        #expect(pro.offered == [.micronutrients])
    }

    @Test("every feature maps to its own flag and Bool")
    func everyFeatureIsWired() {
        for feature in ProFeature.allCases {
            #expect(ProFeatures(enabled: [feature]).isEnabled(feature))
            #expect(ProFeatures(enabled: [feature]).offered == [feature])
            #expect(ProFeatures.allOn.isEnabled(feature))
            #expect(feature.isFlagOn == ProFeature.flaggedOn.contains(feature))
        }
        #expect(ProFeatures(enabled: [.themeEditor], locked: [.themeEditor]).locked.isEmpty,
                "an unlocked feature is never also locked")
    }

    @Test("the fasting card shows only with the feature on and the user's switch on")
    func fastingGate() {
        #expect(ProFeatures.allOn.showsFasting(enabledByUser: true))
        #expect(!ProFeatures.allOn.showsFasting(enabledByUser: false))
        #expect(!ProFeatures.current.showsFasting(enabledByUser: true))
    }
}
