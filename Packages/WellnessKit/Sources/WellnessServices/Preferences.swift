import Foundation
import WellnessModels

public struct EffectiveTargets: Sendable, Equatable {
    public var kcal: Double
    public var protein: Double
    public var carbs: Double
    public var fat: Double
}

public final class Preferences: @unchecked Sendable {
    private let defaults: UserDefaults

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

    public var sleepGoalHours: Double {
        get {
            let v = defaults.double(forKey: Self.sleepGoalHoursKey)
            return v > 0 ? v : Self.defaultSleepGoalHours
        }
        set { defaults.set(newValue, forKey: Self.sleepGoalHoursKey) }
    }

    // MARK: - Timeframe

    private static let globalTimeframeKey = "global_timeframe_mode"
    private static let mealsTimeframeKey = "meals_timeframe_mode"
    private static let workoutsTimeframeKey = "workouts_timeframe_mode"
    private static let sleepTimeframeKey = "sleep_timeframe_mode"

    public enum TimeframeMode: String, Codable, Sendable { case day, week }

    public var globalTimeframe: TimeframeMode {
        get { readEnum(Self.globalTimeframeKey) ?? .day }
        set { defaults.set(newValue.rawValue, forKey: Self.globalTimeframeKey) }
    }

    public var mealsTimeframeOverride: TimeframeMode? {
        get { readEnum(Self.mealsTimeframeKey) }
        set { writeOptionalEnum(newValue, forKey: Self.mealsTimeframeKey) }
    }

    public var workoutsTimeframeOverride: TimeframeMode? {
        get { readEnum(Self.workoutsTimeframeKey) }
        set { writeOptionalEnum(newValue, forKey: Self.workoutsTimeframeKey) }
    }

    public var sleepTimeframeOverride: TimeframeMode? {
        get { readEnum(Self.sleepTimeframeKey) }
        set { writeOptionalEnum(newValue, forKey: Self.sleepTimeframeKey) }
    }

    public var effectiveMealsTimeframe: TimeframeMode { mealsTimeframeOverride ?? globalTimeframe }
    public var effectiveWorkoutsTimeframe: TimeframeMode { workoutsTimeframeOverride ?? globalTimeframe }
    public var effectiveSleepTimeframe: TimeframeMode { sleepTimeframeOverride ?? globalTimeframe }

    // MARK: - Workout metric

    public enum WorkoutMetricMode: String, Codable, Sendable { case count, time }

    private static let workoutMetricKey = "workout_metric_mode"

    public var workoutMetricMode: WorkoutMetricMode {
        get { readEnum(Self.workoutMetricKey) ?? .count }
        set { defaults.set(newValue.rawValue, forKey: Self.workoutMetricKey) }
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

    private static let preferenceKeysOwnedElsewhere: Set<String> = [
        "scheduled_events", "user_profile",
    ]

    public func encodeAll() -> [String: Any] {
        var out: [String: Any] = [:]
        let dict = defaults.dictionaryRepresentation()
        for (key, value) in dict {
            if Self.preferenceKeysOwnedElsewhere.contains(key) { continue }
            let tag: String
            switch value {
            case is Bool:   tag = "b"
            case is Int:    tag = "i"
            case is Double: tag = "d"
            case is String: tag = "s"
            case is [String]: tag = "l"
            default: continue
            }
            out[key] = ["t": tag, "v": value]
        }
        return out
    }

    public func restoreAll(from encoded: [String: Any]) {
        for (key, wrapper) in encoded {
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
