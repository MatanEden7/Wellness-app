import Foundation
import WellnessModels

/// What the current release ships with. Features left out of a release are
/// parked here, not deleted: the code, strings and tests stay, and flipping a
/// flag brings the feature back.
///
/// Parked for the first release:
/// - English (`hebrewOnly`): the app runs in Hebrew only; the English catalog,
///   the language pickers and the content-language switch stay in the code.
/// - The big calorie number and bar on the Dashboard (`showsCalorieHero`):
///   calories are now one bar among the macros.
public enum ReleaseScope {
    /// The app runs in Hebrew only — interface and generated content.
    public static let hebrewOnly = true

    /// The Dashboard's large calorie figure with its own wide bar, above the macros.
    public static let showsCalorieHero = false

    /// The one language this release runs in, or `nil` when the user may choose.
    public static var fixedLanguage: AppLanguage? { hebrewOnly ? .hebrew : nil }

    /// Pins the interface language before anything reads it, so `Bundle` picks
    /// the Hebrew strings even on an English device. Call first thing at launch.
    /// Returns `true` when stored content was generated in another language and
    /// needs switching (`ContentLanguageService`).
    @discardableResult
    public static func enforceLanguage(_ defaults: UserDefaults = .standard) -> Bool {
        guard let language = fixedLanguage else { return false }
        if (defaults.array(forKey: "AppleLanguages") as? [String])?.first != language.rawValue {
            defaults.set([language.rawValue], forKey: "AppleLanguages")
        }
        let stored = defaults.string(forKey: SetupFlags.contentLanguageKey).flatMap(AppLanguage.init(rawValue:))
        return stored != nil && stored != language
    }
}
