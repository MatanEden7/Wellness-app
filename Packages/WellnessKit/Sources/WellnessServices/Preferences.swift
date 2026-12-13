import Foundation
import WellnessModels

public struct EffectiveTargets: Sendable, Equatable {
    public var kcal: Double
    public var protein: Double
    public var carbs: Double
    public var fat: Double

    public init(kcal: Double, protein: Double, carbs: Double, fat: Double) {
        self.kcal = kcal; self.protein = protein; self.carbs = carbs; self.fat = fat
    }
}

public final class Preferences: @unchecked Sendable {
    let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public init(suiteName: String) {
        self.defaults = UserDefaults(suiteName: suiteName) ?? .standard
    }

    // MARK: - Content language

    private static let contentLanguageKey = "content_language"

    public var contentLanguage: AppLanguage {
        get {
            defaults.string(forKey: Self.contentLanguageKey)
                .flatMap(AppLanguage.init(rawValue:)) ?? .english
        }
        set { defaults.set(newValue.rawValue, forKey: Self.contentLanguageKey) }
    }

    // MARK: - Appearance (GAP-3)

    public static let appearanceModeKey = "appearance_mode"
    public static let accentColorHexKey = "accentColorHex"

    public enum AppearanceMode: String, Codable, Sendable, CaseIterable { case system, light, dark }

    public var appearanceMode: AppearanceMode {
        get { readEnum(Self.appearanceModeKey) ?? .system }
        set { defaults.set(newValue.rawValue, forKey: Self.appearanceModeKey) }
    }

    // MARK: - Vitamins & minerals

    /// Off by default: the Meals screen stays as simple as it was until asked.
    public static let micronutrientsEnabledKey = "micronutrients_enabled"

    public var micronutrientsEnabled: Bool {
        get { defaults.bool(forKey: Self.micronutrientsEnabledKey) }
        set { defaults.set(newValue, forKey: Self.micronutrientsEnabledKey) }
    }

    // MARK: - Intermittent fasting (Pro, F5)

    /// The user's own switch for the fasting card on Home, under Settings → What
    /// to show. On by default (missing = on): someone who bought Pro sees what they
    /// bought; only read while `ReleaseScope.proFasting` is on.
    public static let fastingShownKey = "fasting_shown"
    /// The preset the timer starts with next time (`FastingPreset.rawValue`).
    public static let fastingPresetKey = "fasting_preset"
    /// The hours of a custom fast, inside `FastingPreset.customHoursRange`.
    public static let fastingCustomHoursKey = "fasting_custom_hours"

    public var fastingShown: Bool {
        get { defaults.object(forKey: Self.fastingShownKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Self.fastingShownKey) }
    }

    public var fastingPreset: FastingPreset {
        get { defaults.string(forKey: Self.fastingPresetKey).flatMap(FastingPreset.init(rawValue:)) ?? .sixteenEight }
        set { defaults.set(newValue.rawValue, forKey: Self.fastingPresetKey) }
    }

    public var fastingCustomHours: Int {
        get {
            let v = defaults.integer(forKey: Self.fastingCustomHoursKey)
            let r = FastingPreset.customHoursRange
            return v > 0 ? min(max(v, r.lowerBound), r.upperBound) : FastingPreset.defaultCustomHours
        }
        set {
            let r = FastingPreset.customHoursRange
            defaults.set(min(max(newValue, r.lowerBound), r.upperBound), forKey: Self.fastingCustomHoursKey)
        }
    }

    // MARK: - Water (W3)

    /// The user's own switch for water tracking, under Settings. Off by default:
    /// the Dashboard stays as it was until asked (only read while
    /// `ReleaseScope.showsWaterTracking` is on).
    public static let waterTrackingEnabledKey = "water_tracking_enabled"
    public static let waterGlassMlKey = "water_glass_ml"
    public static let waterGoalGlassesKey = "water_goal_glasses"
    /// Write each glass to Apple Health as dietary water (only while Health is connected).
    public static let waterWritesToHealthKey = "water_writes_to_health"

    public var waterTrackingEnabled: Bool {
        get { defaults.bool(forKey: Self.waterTrackingEnabledKey) }
        set { defaults.set(newValue, forKey: Self.waterTrackingEnabledKey) }
    }

    /// Glass size, ml: 250 until changed, always inside `WaterDay.glassMlRange`.
    public var waterGlassMl: Int {
        get {
            let v = defaults.integer(forKey: Self.waterGlassMlKey)
            return v > 0 ? min(max(v, WaterDay.glassMlRange.lowerBound), WaterDay.glassMlRange.upperBound)
                : WaterDay.defaultGlassMl
        }
        set {
            defaults.set(min(max(newValue, WaterDay.glassMlRange.lowerBound), WaterDay.glassMlRange.upperBound),
                         forKey: Self.waterGlassMlKey)
        }
    }

    /// Daily goal, glasses: 8 until changed, always inside `WaterDay.goalGlassesRange`.
    public var waterGoalGlasses: Int {
        get {
            let v = defaults.integer(forKey: Self.waterGoalGlassesKey)
            return v > 0 ? min(max(v, WaterDay.goalGlassesRange.lowerBound), WaterDay.goalGlassesRange.upperBound)
                : WaterDay.defaultGoalGlasses
        }
        set {
            defaults.set(min(max(newValue, WaterDay.goalGlassesRange.lowerBound), WaterDay.goalGlassesRange.upperBound),
                         forKey: Self.waterGoalGlassesKey)
        }
    }

    /// On until turned off; it only matters while Apple Health is connected.
    public var waterWritesToHealth: Bool {
        get { defaults.object(forKey: Self.waterWritesToHealthKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Self.waterWritesToHealthKey) }
    }

    // MARK: - What to show (L14)

    /// Whether `area` is shown: `true` until the user turns it off.
    public func areaShown(_ area: AppArea) -> Bool {
        defaults.object(forKey: area.storageKey) as? Bool ?? true
    }

    public func setAreaShown(_ area: AppArea, _ shown: Bool) {
        defaults.set(shown, forKey: area.storageKey)
    }

    // MARK: - Advanced theme

    /// `ThemePreset.id`, or `ThemePreset.customId` when the user edited colours.
    public static let themePresetKey = "theme_preset_id"
    /// JSON `ThemePalette`; only read when the preset is custom.
    public static let themeCustomPaletteKey = "theme_custom_palette"

    public var themePresetId: String {
        get { defaults.string(forKey: Self.themePresetKey) ?? ThemePreset.classicId }
        set { defaults.set(newValue, forKey: Self.themePresetKey) }
    }

    public var customThemePalette: ThemePalette? {
        get { ThemePalette.decoded(defaults.string(forKey: Self.themeCustomPaletteKey)) }
        set { defaults.set(newValue?.encoded(), forKey: Self.themeCustomPaletteKey) }
    }

    /// The palette in effect: the custom one when selected (and valid), else the preset.
    public var activeThemePalette: ThemePalette {
        if themePresetId == ThemePreset.customId, let custom = customThemePalette { return custom }
        return ThemePreset.preset(id: themePresetId)?.palette ?? .systemDefault
    }

    // MARK: - Nutrition goals

    private static let sleepGoalHoursKey = "sleep_goal_hours"

    /// Targets are derived from the profile (`profile.calorieTarget`, …) and are
    /// NOT persisted here — a stored copy drifted from the profile (ARC-5,
    /// ALN-2). Only an explicit user override is stored; nil means "use the
    /// derived target".
    public static let calorieOverrideRange: ClosedRange<Double> = 800...20_000
    public static let macroOverrideRange: ClosedRange<Double> = 10...600

    private static let calorieOverrideKey = "calorie_goal_override"
    private static let proteinOverrideKey = "protein_goal_override"
    private static let carbsOverrideKey = "carbs_goal_override"
    private static let fatOverrideKey = "fat_goal_override"

    public var calorieOverride: Double? {
        get { defaults.object(forKey: Self.calorieOverrideKey) as? Double }
        set { setOptionalDouble(newValue.map { $0.clamped(to: Self.calorieOverrideRange) }, forKey: Self.calorieOverrideKey) }
    }

    public var proteinOverride: Double? {
        get { defaults.object(forKey: Self.proteinOverrideKey) as? Double }
        set { setOptionalDouble(newValue.map { $0.clamped(to: Self.macroOverrideRange) }, forKey: Self.proteinOverrideKey) }
    }

    public var carbsOverride: Double? {
        get { defaults.object(forKey: Self.carbsOverrideKey) as? Double }
        set { setOptionalDouble(newValue.map { $0.clamped(to: Self.macroOverrideRange) }, forKey: Self.carbsOverrideKey) }
    }

    public var fatOverride: Double? {
        get { defaults.object(forKey: Self.fatOverrideKey) as? Double }
        set { setOptionalDouble(newValue.map { $0.clamped(to: Self.macroOverrideRange) }, forKey: Self.fatOverrideKey) }
    }

    /// The targets the app should use: an explicit override where the user set
    /// one, otherwise what the profile derives.
    public func effectiveTargets(for profile: UserProfile) -> EffectiveTargets {
        EffectiveTargets(
            kcal: calorieOverride ?? profile.calorieTarget,
            protein: proteinOverride ?? profile.proteinTargetG,
            carbs: carbsOverride ?? profile.carbsTargetG,
            fat: fatOverride ?? profile.fatTargetG
        )
    }

    public func clearGoalOverrides() {
        for key in [Self.calorieOverrideKey, Self.proteinOverrideKey, Self.carbsOverrideKey, Self.fatOverrideKey] {
            defaults.removeObject(forKey: key)
        }
    }

    /// Removed duplicates of the derived targets. Kept as inert stubs so the
    /// remaining writer (DemoSeedService) still compiles; they store nothing.
    @available(*, deprecated, message: "Targets are derived from the profile; use *Override for user-set goals.")
    public var calorieGoal: Double? { get { nil } set { } }
    @available(*, deprecated, message: "Targets are derived from the profile; use *Override for user-set goals.")
    public var proteinGoal: Double? { get { nil } set { } }
    @available(*, deprecated, message: "Targets are derived from the profile; use *Override for user-set goals.")
    public var carbsGoal: Double? { get { nil } set { } }
    @available(*, deprecated, message: "Targets are derived from the profile; use *Override for user-set goals.")
    public var fatGoal: Double? { get { nil } set { } }

    public static let defaultSleepGoalHours: Double = 8.0

    // MARK: - Apple Health

    /// The user connected Apple Health in Settings. Not in backups: a permission
    /// belongs to the device, and a restore on a new phone must ask again.
    public static let healthEnabledKey = "health_enabled"

    public var healthEnabled: Bool {
        get { defaults.bool(forKey: Self.healthEnabledKey) }
        set { defaults.set(newValue, forKey: Self.healthEnabledKey) }
    }

    // MARK: - Adaptive target prompt

    private static let targetSuggestionSnoozedUntilKey = "target_suggestion_snoozed_until"

    /// "Not now" on the suggested calorie target hides it until this date. Not in
    /// backups: it's a reminder, not a setting.
    public var targetSuggestionSnoozedUntil: Date? {
        get { defaults.object(forKey: Self.targetSuggestionSnoozedUntilKey) as? Date }
        set { defaults.set(newValue, forKey: Self.targetSuggestionSnoozedUntilKey) }
    }

    public var sleepGoalHours: Double {
        get {
            let v = defaults.double(forKey: Self.sleepGoalHoursKey)
            return v > 0 ? v : Self.defaultSleepGoalHours
        }
        set { defaults.set(newValue, forKey: Self.sleepGoalHoursKey) }
    }

    // MARK: - Timeframe

    // One global Day/Week mode, read by Dashboard, Meals and Sleep (GAP-6). The
    // per-section overrides and `effective*Timeframe` were never read by any
    // screen and have been removed.
    public static let globalTimeframeKey = "global_timeframe_mode"

    public enum TimeframeMode: String, Codable, Sendable { case day, week }

    public var globalTimeframe: TimeframeMode {
        get { readEnum(Self.globalTimeframeKey) ?? .day }
        set { defaults.set(newValue.rawValue, forKey: Self.globalTimeframeKey) }
    }

    // MARK: - Workout metric

    public enum WorkoutMetricMode: String, Codable, Sendable { case count, time }

    private static let workoutMetricKey = "workout_metric_mode"

    public var workoutMetricMode: WorkoutMetricMode {
        get { readEnum(Self.workoutMetricKey) ?? .count }
        set { defaults.set(newValue.rawValue, forKey: Self.workoutMetricKey) }
    }

    // MARK: - Workout session length (W-1)

    /// How long a generated workout may take, in minutes. Lives here, not in the
    /// profile: the SwiftData schema stays untouched, and the generator only
    /// needs it when templates are rebuilt.
    public static let sessionLengthMinutesKey = "workout_session_minutes"
    public static let sessionLengthOptions = [30, 45, 60]
    public static let defaultSessionLengthMinutes = 45

    /// One of `sessionLengthOptions`; anything else stored reads as the default.
    public var sessionLengthMinutes: Int {
        get {
            let v = defaults.integer(forKey: Self.sessionLengthMinutesKey)
            return Self.sessionLengthOptions.contains(v) ? v : Self.defaultSessionLengthMinutes
        }
        set {
            let v = Self.sessionLengthOptions.contains(newValue) ? newValue : Self.defaultSessionLengthMinutes
            defaults.set(v, forKey: Self.sessionLengthMinutesKey)
        }
    }

    // MARK: - Rest timer

    private static let defaultRestTimeKey = "default_rest_time"
    private static let restTimerSoundKey = "rest_timer_sound_enabled"
    private static let restTimerVolumeKey = "rest_timer_volume"

    public var defaultRestTimeSeconds: Int {
        get {
            let v = defaults.integer(forKey: Self.defaultRestTimeKey)
            return v > 0 ? v : 90
        }
        set { defaults.set(newValue, forKey: Self.defaultRestTimeKey) }
    }

    public var restTimerSoundEnabled: Bool {
        get { defaults.object(forKey: Self.restTimerSoundKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Self.restTimerSoundKey) }
    }

    public var restTimerVolume: Double {
        get {
            let v = defaults.object(forKey: Self.restTimerVolumeKey) as? Double
            return v ?? 1.0
        }
        set { defaults.set(newValue, forKey: Self.restTimerVolumeKey) }
    }

    // MARK: - Backup encoding (for export/import round-trip)

    private enum Kind { case bool, int, double, string }

    /// The complete list of keys this app owns, each with its exact type.
    ///
    /// An allowlist, not `dictionaryRepresentation()`: that merges in global
    /// domain keys (`AppleLanguages`, `AppleLocale`, `AppleKeyboards`, ...), and
    /// restoring those pinned them into the app domain (BAK-5). Reading each key
    /// with its declared type also avoids `is Bool` matching an NSNumber 0/1
    /// (BAK-6).
    private static let backupKeys: [(key: String, kind: Kind)] = [
        (contentLanguageKey, .string),
        (calorieOverrideKey, .double), (proteinOverrideKey, .double),
        (carbsOverrideKey, .double), (fatOverrideKey, .double),
        (sleepGoalHoursKey, .double),
        (globalTimeframeKey, .string),
        (workoutMetricKey, .string),
        (defaultRestTimeKey, .int),
        (sessionLengthMinutesKey, .int),
        (restTimerSoundKey, .bool), (restTimerVolumeKey, .double),
        (appearanceModeKey, .string), (accentColorHexKey, .string),
        (themePresetKey, .string), (themeCustomPaletteKey, .string),
        (micronutrientsEnabledKey, .bool),
        (waterTrackingEnabledKey, .bool), (waterGlassMlKey, .int),
        (waterGoalGlassesKey, .int), (waterWritesToHealthKey, .bool),
        (fastingShownKey, .bool), (fastingPresetKey, .string), (fastingCustomHoursKey, .int),
        (homeLayoutKey, .string),
    ] + AppArea.allCases.map { ($0.storageKey, Kind.bool) }

    /// Keys `restoreAll` will accept; anything else in a backup is ignored.
    private static let restorableKeys = Set(backupKeys.map(\.key))

    public func encodeAll() -> [String: Any] {
        var out: [String: Any] = [:]
        for (key, kind) in Self.backupKeys {
            guard defaults.object(forKey: key) != nil else { continue }
            switch kind {
            case .bool:   out[key] = ["t": "b", "v": defaults.bool(forKey: key)]
            case .int:    out[key] = ["t": "i", "v": defaults.integer(forKey: key)]
            case .double: out[key] = ["t": "d", "v": defaults.double(forKey: key)]
            case .string:
                if let v = defaults.string(forKey: key) { out[key] = ["t": "s", "v": v] }
            }
        }
        return out
    }

    /// Removes every key this app owns ("Delete Everything").
    public func removeAll() {
        for (key, _) in Self.backupKeys { defaults.removeObject(forKey: key) }
    }

    public func restoreAll(from encoded: [String: Any]) {
        for (key, wrapper) in encoded where Self.restorableKeys.contains(key) {
            guard let dict = wrapper as? [String: Any],
                  let tag = dict["t"] as? String,
                  let value = dict["v"] else { continue }
            switch tag {
            case "b": if let v = value as? Bool { defaults.set(v, forKey: key) }
            case "i": if let v = value as? Int { defaults.set(v, forKey: key) }
            case "d": if let v = value as? Double { defaults.set(v, forKey: key) }
            case "s": if let v = value as? String { defaults.set(v, forKey: key) }
            case "l": if let v = value as? [String] { defaults.set(v, forKey: key) }
            default: break
            }
        }
    }

    // MARK: - Helpers

    private func setOptionalDouble(_ value: Double?, forKey key: String) {
        if let value { defaults.set(value, forKey: key) }
        else { defaults.removeObject(forKey: key) }
    }

    private func readEnum<E: RawRepresentable>(_ key: String) -> E?
    where E.RawValue == String {
        defaults.string(forKey: key).flatMap(E.init(rawValue:))
    }

    private func writeOptionalEnum<E: RawRepresentable>(_ value: E?, forKey key: String)
    where E.RawValue == String {
        if let value { defaults.set(value.rawValue, forKey: key) }
        else { defaults.removeObject(forKey: key) }
    }
}

private extension Double {
    func clamped(to range: ClosedRange<Double>) -> Double {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
