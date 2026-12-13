import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessServices

@Suite("Preferences")
struct PreferencesTests {

    private func makePrefs() -> (Preferences, UserDefaults) {
        let defaults = TestDefaults.make()
        return (Preferences(defaults: defaults), defaults)
    }

    // MARK: Nutrition goals (GAP-2 / ARC-5)

    @Test func preferencesNutritionGoals() {
        let (prefs, _) = makePrefs()

        #expect(prefs.calorieOverride == nil)
        prefs.calorieOverride = 2500
        #expect(prefs.calorieOverride == 2500)
        prefs.calorieOverride = 50   // clamped into the 800...20,000 range
        #expect(prefs.calorieOverride == 800)
        prefs.calorieOverride = nil
        #expect(prefs.calorieOverride == nil)

        #expect(prefs.sleepGoalHours == 8.0)
        prefs.sleepGoalHours = 7.5
        #expect(prefs.sleepGoalHours == 7.5)
    }

    @Test func goalOverridesFallBackToDerivedTargets() {
        let (prefs, _) = makePrefs()
        let profile = Fixture.profile(
            weightKg: 80, calorieTarget: 2400, proteinTargetG: 150, fatTargetG: 70, carbsTargetG: 250)

        #expect(prefs.effectiveTargets(for: profile) == EffectiveTargets(kcal: 2400, protein: 150, carbs: 250, fat: 70))
        prefs.calorieOverride = 3000
        prefs.proteinOverride = 5      // clamped to the 10 g floor
        let t = prefs.effectiveTargets(for: profile)
        #expect(t.kcal == 3000 && t.protein == 10 && t.carbs == 250)
        prefs.clearGoalOverrides()
        #expect(prefs.effectiveTargets(for: profile).kcal == 2400)
    }

    /// The four stored overrides, so every one gets the same checks.
    enum Override: CaseIterable, CustomTestStringConvertible {
        case calorie, protein, carbs, fat

        var testDescription: String { "\(self)" }
        var range: ClosedRange<Double> { self == .calorie ? Preferences.calorieOverrideRange : Preferences.macroOverrideRange }

        func read(_ p: Preferences) -> Double? {
            switch self {
            case .calorie: p.calorieOverride
            case .protein: p.proteinOverride
            case .carbs: p.carbsOverride
            case .fat: p.fatOverride
            }
        }
        func write(_ p: Preferences, _ v: Double?) {
            switch self {
            case .calorie: p.calorieOverride = v
            case .protein: p.proteinOverride = v
            case .carbs: p.carbsOverride = v
            case .fat: p.fatOverride = v
            }
        }
    }

    @Test("an override is nil until set, then round-trips and can be cleared", arguments: Override.allCases)
    func overrideRoundTrip(which: Override) {
        let (prefs, _) = makePrefs()
        #expect(which.read(prefs) == nil)
        which.write(prefs, which.range.lowerBound + 100)
        #expect(which.read(prefs) == which.range.lowerBound + 100)
        which.write(prefs, nil)
        #expect(which.read(prefs) == nil)
    }

    @Test("an override is clamped into its range at both ends", arguments: Override.allCases)
    func overrideClamps(which: Override) {
        let (prefs, _) = makePrefs()
        which.write(prefs, which.range.lowerBound - 1)
        #expect(which.read(prefs) == which.range.lowerBound)
        which.write(prefs, which.range.upperBound + 1)
        #expect(which.read(prefs) == which.range.upperBound)
        which.write(prefs, which.range.upperBound)           // the bounds themselves are allowed
        #expect(which.read(prefs) == which.range.upperBound)
    }

    @Test("each override is its own value: setting one leaves the others alone")
    func overridesAreIndependent() {
        let (prefs, _) = makePrefs()
        prefs.carbsOverride = 300
        #expect(prefs.calorieOverride == nil && prefs.proteinOverride == nil && prefs.fatOverride == nil)
        prefs.fatOverride = 80
        #expect(prefs.carbsOverride == 300 && prefs.fatOverride == 80)
    }

    @Test("effectiveTargets takes each macro's own override and derives the rest")
    func effectiveTargetsPerMacro() {
        let (prefs, _) = makePrefs()
        let profile = Fixture.profile(
            calorieTarget: 2400, proteinTargetG: 150, fatTargetG: 70, carbsTargetG: 250)
        prefs.carbsOverride = 180
        prefs.fatOverride = 90
        #expect(prefs.effectiveTargets(for: profile) == EffectiveTargets(kcal: 2400, protein: 150, carbs: 180, fat: 90))
    }

    @available(*, deprecated)  // calls the deprecated stubs on purpose
    @Test("the removed stored goals stay inert: they read nil and store nothing")
    func removedGoalStubs() {
        let (prefs, defaults) = makePrefs()
        prefs.calorieGoal = 2500
        prefs.proteinGoal = 150
        prefs.carbsGoal = 250
        prefs.fatGoal = 70
        #expect(prefs.calorieGoal == nil && prefs.proteinGoal == nil)
        #expect(prefs.carbsGoal == nil && prefs.fatGoal == nil)
        #expect(prefs.encodeAll().isEmpty)
        #expect(defaults.dictionaryRepresentation().keys.filter { $0.contains("goal") }.isEmpty)
    }

    @Test("the sleep goal falls back to 8 hours for zero or negative values")
    func sleepGoalFallback() {
        let (prefs, _) = makePrefs()
        prefs.sleepGoalHours = 0
        #expect(prefs.sleepGoalHours == Preferences.defaultSleepGoalHours)
        prefs.sleepGoalHours = -3
        #expect(prefs.sleepGoalHours == Preferences.defaultSleepGoalHours)
    }

    // MARK: Timeframe, workout metric, appearance

    @Test func preferencesTimeframe() {
        let (prefs, _) = makePrefs()

        #expect(prefs.globalTimeframe == .day)
        prefs.globalTimeframe = .week
        #expect(prefs.globalTimeframe == .week)
    }

    @Test("the workout metric defaults to count and round-trips")
    func workoutMetric() {
        let (prefs, _) = makePrefs()
        #expect(prefs.workoutMetricMode == .count)
        prefs.workoutMetricMode = .time
        #expect(prefs.workoutMetricMode == .time)
        prefs.workoutMetricMode = .count
        #expect(prefs.workoutMetricMode == .count)
    }

    @Test("an unrecognised stored enum value reads as the default")
    func unknownEnumValue() {
        let (prefs, defaults) = makePrefs()
        for key in ["workout_metric_mode", "global_timeframe_mode", "appearance_mode"] {
            defaults.set("bogus", forKey: key)
        }
        #expect(prefs.workoutMetricMode == .count)
        #expect(prefs.globalTimeframe == .day)
        #expect(prefs.appearanceMode == .system)
    }

    // MARK: Content language, vitamins

    @Test("the content language defaults to English and round-trips through its stored key")
    func contentLanguage() {
        let (prefs, defaults) = makePrefs()
        #expect(prefs.contentLanguage == .english)
        prefs.contentLanguage = .hebrew
        #expect(prefs.contentLanguage == .hebrew)
        #expect(defaults.string(forKey: "content_language") == AppLanguage.hebrew.rawValue)
        prefs.contentLanguage = .english
        #expect(defaults.string(forKey: "content_language") == AppLanguage.english.rawValue)
    }

    @Test("an unrecognised stored content language reads as English")
    func contentLanguageUnknown() {
        let (prefs, defaults) = makePrefs()
        defaults.set("klingon", forKey: "content_language")
        #expect(prefs.contentLanguage == .english)
    }

    @Test("vitamin tracking is off until asked, and survives a backup")
    func micronutrients() {
        let (prefs, _) = makePrefs()
        #expect(!prefs.micronutrientsEnabled)
        prefs.micronutrientsEnabled = true
        #expect(prefs.micronutrientsEnabled)

        let (restored, _) = makePrefs()
        restored.restoreAll(from: prefs.encodeAll())
        #expect(restored.micronutrientsEnabled)
    }

    // MARK: Rest timer

    @Test("rest timer defaults: 90 s, sound on, full volume")
    func restTimerDefaults() {
        let (prefs, _) = makePrefs()
        #expect(prefs.defaultRestTimeSeconds == 90)
        #expect(prefs.restTimerSoundEnabled)
        #expect(prefs.restTimerVolume == 1.0)
        prefs.defaultRestTimeSeconds = 0     // zero is "unset", not a zero-second rest
        #expect(prefs.defaultRestTimeSeconds == 90)
    }

    // MARK: Which defaults it writes to

    @Test("init(suiteName:) reads and writes that suite, and no other")
    func suiteName() {
        let name = "wellness.tests.suite.\(UUID().uuidString)"
        let other = "wellness.tests.suite.\(UUID().uuidString)"
        defer {
            UserDefaults(suiteName: name)?.removePersistentDomain(forName: name)
            UserDefaults(suiteName: other)?.removePersistentDomain(forName: other)
        }
        let prefs = Preferences(suiteName: name)
        prefs.workoutMetricMode = .time
        prefs.sleepGoalHours = 6.5

        #expect(UserDefaults(suiteName: name)?.string(forKey: "workout_metric_mode") == "time")
        #expect(Preferences(suiteName: name).sleepGoalHours == 6.5)           // a second handle sees it
        #expect(Preferences(suiteName: other).workoutMetricMode == .count)    // another suite does not
    }

    // MARK: Backup encoding (round trip)

    @Test func preferencesBackupEncoding() {
        let (prefs, _) = makePrefs()
        prefs.calorieOverride = 2800
        prefs.globalTimeframe = .week
        prefs.defaultRestTimeSeconds = 120

        let encoded = prefs.encodeAll()
        let (restored, _) = makePrefs()
        restored.restoreAll(from: encoded)

        #expect(restored.calorieOverride == 2800)
        #expect(restored.globalTimeframe == .week)
        #expect(restored.defaultRestTimeSeconds == 120)
    }
}

// MARK: - BAK-5 / BAK-6: preferences

@Suite("Preferences backup")
struct PreferencesBackupTests {
    private func makePrefs() -> (Preferences, UserDefaults) {
        let defaults = TestDefaults.make()
        return (Preferences(defaults: defaults), defaults)
    }

    @Test("only the app's own keys are exported")
    func noSystemKeys() {
        let (prefs, defaults) = makePrefs()
        defaults.set(["en-US"], forKey: "AppleLanguages")
        defaults.set("en_US", forKey: "AppleLocale")
        defaults.set("someone-elses", forKey: "unrelated_key")
        prefs.calorieOverride = 2500
        let keys = Set(prefs.encodeAll().keys)
        #expect(keys == ["calorie_goal_override"])
    }

    @Test("a restore ignores keys it doesn't own")
    func restoreIgnoresForeignKeys() {
        let (prefs, defaults) = makePrefs()
        prefs.restoreAll(from: [
            "AppleLanguages": ["t": "s", "v": "he"],
            "calorie_goal_override": ["t": "d", "v": 1800.0],
        ])
        #expect(defaults.string(forKey: "AppleLanguages") == nil)
        #expect(prefs.calorieOverride == 1800)
    }

    @Test("ints and bools keep their type, even for 0 and 1")
    func typesSurvive() {
        let (prefs, _) = makePrefs()
        prefs.defaultRestTimeSeconds = 1          // an Int that `is Bool` would mistake for true
        prefs.restTimerSoundEnabled = false
        prefs.restTimerVolume = 1                 // a Double that looks like an Int/Bool
        let encoded = prefs.encodeAll()
        let (restored, _) = makePrefs()
        restored.restoreAll(from: encoded)
        #expect(restored.defaultRestTimeSeconds == 1)
        #expect(restored.restTimerSoundEnabled == false)
        #expect(restored.restTimerVolume == 1)
        #expect((encoded["default_rest_time"] as? [String: Any])?["t"] as? String == "i")
        #expect((encoded["rest_timer_sound_enabled"] as? [String: Any])?["t"] as? String == "b")
    }

    @Test("appearance mode round-trips and removeAll clears it")
    func appearanceAndReset() {
        let (prefs, _) = makePrefs()
        prefs.appearanceMode = .dark
        let (restored, _) = makePrefs()
        restored.restoreAll(from: prefs.encodeAll())
        #expect(restored.appearanceMode == .dark)
        restored.removeAll()
        #expect(restored.appearanceMode == .system)
    }
}

@Suite("Preferences — intermittent fasting")
struct FastingPreferencesTests {
    @Test("the Home card is on until switched off; preset 16:8 and 14 custom hours by default")
    func defaults() {
        let p = Preferences(defaults: TestDefaults.make())
        #expect(p.fastingShown)
        #expect(p.fastingPreset == .sixteenEight)
        #expect(p.fastingCustomHours == FastingPreset.defaultCustomHours)
        p.fastingShown = false
        p.fastingPreset = .twentyFour
        p.fastingCustomHours = 99
        #expect(!p.fastingShown)
        #expect(p.fastingPreset == .twentyFour)
        #expect(p.fastingCustomHours == FastingPreset.customHoursRange.upperBound)
    }

    @Test("the fasting choices travel in the backup")
    func backedUp() {
        let src = Preferences(defaults: TestDefaults.make())
        src.fastingShown = false
        src.fastingPreset = .custom
        src.fastingCustomHours = 13
        let dst = Preferences(defaults: TestDefaults.make())
        dst.restoreAll(from: src.encodeAll())
        #expect(!dst.fastingShown)
        #expect(dst.fastingPreset == .custom)
        #expect(dst.fastingCustomHours == 13)
    }
}
