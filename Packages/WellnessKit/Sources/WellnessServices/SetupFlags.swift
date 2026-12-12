import Foundation
import WellnessModels

/// UserDefaults keys for first-run setup. Setup is "complete" only once
/// generation has fully succeeded — this replaces the old "foods table is
/// non-empty" check, which was true after a half-finished seed and false-negative
/// after a profile reset (SET-1, Improvement #7).
public enum SetupFlags {
    /// Bump when a release needs existing users to regenerate.
    public static let currentVersion = 1
    public static let versionKey = "setup_version"
    /// Onboarding's "generate schedule" toggle (SET-2). Absent means yes.
    public static let wantsScheduleKey = "wants_generated_schedule"
    /// Explicit content-language choice; absent means "never chosen" (SET-3).
    public static let contentLanguageKey = "content_language"

    /// Set when onboarding finishes; the plan reveal (O-7) shows once setup has
    /// built the plan, then clears it. Absent means nothing to reveal.
    public static let planRevealPendingKey = "plan_reveal_pending"

    public static func isPlanRevealPending(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: planRevealPendingKey)
    }

    public static func setPlanRevealPending(_ pending: Bool, _ defaults: UserDefaults = .standard) {
        if pending { defaults.set(true, forKey: planRevealPendingKey) }
        else { defaults.removeObject(forKey: planRevealPendingKey) }
    }

    /// Show the reveal only for a plan that exists.
    public static func shouldRevealPlan(_ defaults: UserDefaults = .standard) -> Bool {
        isPlanRevealPending(defaults) && isSetupComplete(defaults)
    }

    public static func isSetupComplete(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.integer(forKey: versionKey) >= currentVersion
    }

    public static func markSetupComplete(_ defaults: UserDefaults = .standard) {
        defaults.set(currentVersion, forKey: versionKey)
    }

    public static func resetSetup(_ defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: versionKey)
    }

    public static func wantsSchedule(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: wantsScheduleKey) as? Bool ?? true
    }

    /// The language content should be generated in: an explicit choice wins,
    /// otherwise the device language. `Preferences.contentLanguage` can't tell
    /// "chose English" from "never chose" (it defaults to English), so this
    /// reads the raw key.
    public static func resolvedContentLanguage(
        _ defaults: UserDefaults = .standard,
        preferredLanguages: [String] = Locale.preferredLanguages
    ) -> AppLanguage {
        if let raw = defaults.string(forKey: contentLanguageKey), let explicit = AppLanguage(rawValue: raw) {
            return explicit
        }
        return preferredLanguages.first?.hasPrefix("he") == true ? .hebrew : .english
    }

    /// One language choice drives both content and UI (SET-9 / ALN-3): the
    /// explicit content-language key, and `AppleLanguages` so the interface
    /// follows on next launch. Onboarding and Settings both come through here so
    /// the coupling can't drift.
    public static func applyLanguage(_ language: AppLanguage, defaults: UserDefaults = .standard) {
        defaults.set(language.rawValue, forKey: contentLanguageKey)
        defaults.set([language.rawValue], forKey: "AppleLanguages")
    }
}
