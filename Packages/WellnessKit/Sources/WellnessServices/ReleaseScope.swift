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
/// - The "Finish workout?" confirmation (`confirmsFinishWorkout`): Finish ends the
///   workout at once.
/// - The empty Favourites sections on Meals and Workouts (`showsEmptyFavorites`):
///   the section only appears once something is starred.
/// - The two delete buttons, Profile → Delete Profile and Backup → Delete All Data
///   (`separateDeleteButtons`, FR-E): one "Delete all my data" under Backup
///   replaces both.
///
/// Free features built ahead and hidden until switched on — read them through
/// `LaterFeatures`, never directly in a view:
/// - Water tracking (`showsWaterTracking`, W3).
/// - Nutrition-label photo (`showsLabelScan`, Q5).
///
/// Paid (Pro) features — `docs/FEATURE_BRIEFS.md` "FF". Each has its own `pro…` flag:
/// `false` = hidden (the free app as shipped), `true` = on. Once the subscription
/// exists a Pro feature shows only when its flag is `true` and the user has Pro.
/// Read them through `ProFeatures`, never directly in a view.
/// - The custom theme editor (`proThemeEditor`): editing every colour in
///   `AdvancedThemeScreen`. The preset themes and the accent colour stay free.
/// - Vitamins & minerals (`proMicronutrients`): the Settings switch, the Meals
///   card and `MicronutrientsScreen`.
public enum ReleaseScope {
    /// The app runs in Hebrew only — interface and generated content.
    public static let hebrewOnly = true

    /// The Dashboard's large calorie figure with its own wide bar, above the macros.
    public static let showsCalorieHero = false

    /// Ask "Finish workout?" before ending a session.
    public static let confirmsFinishWorkout = false

    /// Show the Favourites section (with its "star something" hint) when it is empty.
    public static let showsEmptyFavorites = false

    /// Profile → Delete Profile and the old Backup → Delete All Data, instead of the
    /// one "Delete all my data" reset (FR-E).
    public static let separateDeleteButtons = false

    /// Pro: the custom theme editor (every colour, light and dark).
    public static let proThemeEditor = false

    /// Pro: Vitamins & minerals (Settings switch, Meals card, `MicronutrientsScreen`).
    public static let proMicronutrients = false

    /// Water tracking (W3): glasses per day vs. a goal, a Dashboard tile, water in
    /// the Today widget, optional Apple Health write. Free; hidden until switched on.
    public static let showsWaterTracking = false

    /// Photograph a nutrition label (Q5) on the barcode "not found" / offline path:
    /// on-device text reading fills the food editor. Free; hidden until switched on.
    public static let showsLabelScan = false

    /// iCloud sync of all data (CloudKit private database). Off: needs the paid
    /// Apple Developer account and the iCloud capability — docs/ICLOUD_SYNC.md.
    public static let syncsToICloud = false

    /// The CloudKit container the switch will use.
    public static let iCloudContainer = "iCloud.com.matan.wellnessx123"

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
