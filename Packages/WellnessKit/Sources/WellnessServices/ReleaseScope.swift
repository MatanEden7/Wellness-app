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
/// - Custom Home editor (`showsHomeEditor`, F6 H1/H2): edit mode and the card gallery.
///
/// Paid (Pro) features — `docs/FEATURE_BRIEFS.md` "FF". Each has its own `pro…` flag:
/// `false` = hidden (the free app as shipped), `true` = on. Once the subscription
/// exists a Pro feature shows only when its flag is `true` and the user has Pro.
/// Read them through `ProFeatures`, never directly in a view.
/// - The custom theme editor (`proThemeEditor`): editing every colour in
///   `AdvancedThemeScreen`. The preset themes and the accent colour stay free.
/// - Vitamins & minerals (`proMicronutrients`): the Settings switch, the Meals
///   card and `MicronutrientsScreen`.
/// - Smart progression (`proSmartProgression`, W-7): after each session the plan's
///   weights / reps follow what was logged, deload weeks, "your plan adjusted" note
///   and a per-template history. Off: the "+2.5 kg" hint as before.
/// - Deep insights (`proDeepInsights`, I-7): twelve-week insights across food,
///   training and sleep in the insights card, and the monthly report.
/// - Intermittent fasting (`proFasting`, F5): a fasting timer with 16:8 / 18:6 /
///   20:4 / custom, a centered Home card, an end-of-fast notification and a history.
/// - Body measurements (`proMeasurements`, F5): waist, chest, hips, arm and thigh in
///   cm with optional progress photos kept on the device only, and a trend chart on
///   Analytics.
/// - Custom Home extras (`proCustomHome`, F6 H3/H4): card sizes and up to three
///   Home pages. Locked: every card medium, pages 2–3 kept but hidden.
///
/// The subscription itself (`proSubscription`, §16): StoreKit 2, the paywall, the
/// Settings → Pro row and the early-user gift. While it is `false` the app behaves
/// as before — each `pro…` flag alone decides whether its feature shows.
public enum ReleaseScope {
    /// The app runs in Hebrew only — interface and generated content.
    /// Also ships the app and widget bundles Hebrew-only (Info.plist `he`, the
    /// "Hebrew-only bundle" build phase); setting this `false` needs `en` restored in
    /// `App/Resources/Info.plist` and `Widgets/Info.plist` (BR-2).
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

    /// Pro: smart progression — the plan adapts after each session, with deload weeks.
    public static let proSmartProgression = false

    /// Pro: deep insights (I-7) — cross-area insights in the insights card and the
    /// monthly report on Analytics.
    public static let proDeepInsights = false

    /// Pro: intermittent fasting (F5) — the fasting timer, its Home card, the
    /// end-of-fast notification and the history list.
    public static let proFasting = false

    /// Pro: body measurements (F5) — five sites in cm, optional on-device progress
    /// photos (never uploaded, never in iCloud or the backup file), Analytics chart.
    public static let proMeasurements = false

    /// Water tracking (W3): glasses per day vs. a goal, a Dashboard tile, water in
    /// the Today widget, optional Apple Health write. Free; hidden until switched on.
    public static let showsWaterTracking = false

    /// Settings → "What to show" (L14, §22) and onboarding's "What do you want to
    /// track?": hide Meals / Workouts / Sleep / weight / schedule / insights. Free.
    /// `false`: every area shown and neither entry appears (the app as before).
    public static let showsAreaChoices = true

    /// Photograph a nutrition label (Q5) on the barcode "not found" / offline path:
    /// on-device text reading fills the food editor. Free; hidden until switched on.
    public static let showsLabelScan = false

    /// Custom Home (F6 H1/H2, `docs/FEATURE_BRIEFS.md` §25): long-press or "Edit Home"
    /// to reorder, remove and add cards from a gallery; also the interactive widget
    /// buttons (H6: +1 glass, Weigh in, Mark done). Free; hidden until switched on.
    /// `false`: Home is the fixed card list it has always been.
    public static let showsHomeEditor = false

    /// The Apple Watch app and its complications (§25 Watch): `true` embeds
    /// `WellnessWatch.app` in the iPhone app (the "Embed Watch app" build phase reads
    /// this line). Build the `WellnessWatch` scheme (or add it to the WellnessApp scheme)
    /// first. `false`: the iPhone app ships exactly as before. Developer-account steps:
    /// `docs/RELEASE.md` §2.
    public static let showsWatchApp = false

    /// Control Center / Lock Screen / Action button controls (§25, iOS 18): "+1 glass
    /// of water", "Log a meal", "Log a favourite meal", and "Start / stop fast" (also
    /// needs `proFasting`). Free. They also need `showsHomeEditor` (their taps go through
    /// the widget-button queue). Compiled in by the extension's build setting
    /// `WELLNESS_WIDGET_CONTROLS` — set it to YES with this (a test checks; docs/RELEASE.md).
    /// `false`: no controls in the controls gallery.
    public static let showsWidgetControls = false

    /// Pro: Custom Home extras (F6 H3–H5) — up to three Home pages and per-widget
    /// settings (rows, widths and big widgets are free), the "Today, your way" and "My stats" widgets. Home extras need
    /// `showsHomeEditor` on to be reachable.
    public static let proCustomHome = false

    /// The Pro subscription (StoreKit 2, paywall, Settings → Pro, early-user gift).
    /// `false`: no store code runs and each `pro…` flag alone shows its feature.
    /// `true`: a Pro feature shows when its flag is on **and** the user has Pro;
    /// otherwise its entry shows locked with a Pro badge that opens the paywall.
    public static let proSubscription = false

    /// Early users get Pro free for `ProGift.days` days. "Early" means the app was
    /// first downloaded in a build whose number is below this one.
    ///
    /// On iOS `AppTransaction.originalAppVersion` is the **build number**
    /// (`CFBundleVersion`, Xcode's `CURRENT_PROJECT_VERSION`) of the first download,
    /// not the marketing version. So: keep every free build below this number and
    /// give the first build that ships with `proSubscription = true` this number or
    /// higher. Compared numerically, part by part ("99" < "100", "1.9" < "1.10").
    public static let firstPaidAppVersion = "100"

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
