import Foundation
import WellnessModels

/// One paid feature. Adding a Pro feature: a `pro…` flag in `ReleaseScope`, a case
/// here (with its flag in `isFlagOn`), a `Bool` on `ProFeatures` (with its line in
/// `init(enabled:locked:)`), and a paywall line in `ProFeatureCopy` (WellnessUI).
public enum ProFeature: String, CaseIterable, Sendable, Hashable {
    case themeEditor
    case micronutrients
    case smartProgression
    case deepInsights
    case fasting
    case measurements
    case customHome

    /// The feature's own `pro…` flag in `ReleaseScope`.
    public var isFlagOn: Bool {
        switch self {
        case .themeEditor: ReleaseScope.proThemeEditor
        case .micronutrients: ReleaseScope.proMicronutrients
        case .smartProgression: ReleaseScope.proSmartProgression
        case .deepInsights: ReleaseScope.proDeepInsights
        case .fasting: ReleaseScope.proFasting
        case .measurements: ReleaseScope.proMeasurements
        case .customHome: ReleaseScope.proCustomHome
        }
    }

    /// Every feature whose flag is on in this build.
    public static var flaggedOn: Set<ProFeature> { Set(allCases.filter(\.isFlagOn)) }
}

/// Which paid (Pro) features this build shows. Built from the `pro…` flags in
/// `ReleaseScope` and, once `ReleaseScope.proSubscription` is on, the user's Pro
/// entitlement; views read it from the environment (`\.proFeatures`) so tests
/// can host a screen with a feature on without changing the shipped flags.
/// Turning a feature off hides its entry points only — code, strings and stored
/// settings stay.
public struct ProFeatures: Equatable, Sendable {
    /// The custom theme editor (`ReleaseScope.proThemeEditor`).
    public var themeEditor: Bool
    /// Vitamins & minerals (`ReleaseScope.proMicronutrients`).
    public var micronutrients: Bool
    /// Smart progression: the plan adapts to what was lifted, with deload weeks
    /// (`ReleaseScope.proSmartProgression`, W-7).
    public var smartProgression: Bool
    /// Deep insights and the monthly report (`ReleaseScope.proDeepInsights`).
    public var deepInsights: Bool
    /// Intermittent fasting timer, Home card and history (`ReleaseScope.proFasting`, F5).
    public var fasting: Bool
    /// Body measurements, progress photos and their chart (`ReleaseScope.proMeasurements`, F5).
    public var measurements: Bool
    /// Custom Home sizes and pages (`ReleaseScope.proCustomHome`, F6 H3/H4).
    public var customHome: Bool
    /// Features whose flag is on but the user has no Pro: their entry shows with a
    /// Pro badge that opens the paywall. Always empty while the subscription is off.
    public var locked: Set<ProFeature>

    public init(
        themeEditor: Bool, micronutrients: Bool,
        smartProgression: Bool = false, deepInsights: Bool = false,
        fasting: Bool = false, measurements: Bool = false,
        customHome: Bool = false,
        locked: Set<ProFeature> = []
    ) {
        self.themeEditor = themeEditor
        self.micronutrients = micronutrients
        self.smartProgression = smartProgression
        self.deepInsights = deepInsights
        self.fasting = fasting
        self.measurements = measurements
        self.customHome = customHome
        self.locked = locked
    }

    /// Unlocked = `enabled`; shown with a Pro badge = `locked`.
    public init(enabled: Set<ProFeature>, locked: Set<ProFeature> = []) {
        self.init(
            themeEditor: enabled.contains(.themeEditor),
            micronutrients: enabled.contains(.micronutrients),
            smartProgression: enabled.contains(.smartProgression),
            deepInsights: enabled.contains(.deepInsights),
            fasting: enabled.contains(.fasting),
            measurements: enabled.contains(.measurements),
            customHome: enabled.contains(.customHome),
            locked: locked.subtracting(enabled)
        )
    }

    /// The features a user of this build has, given whether they have Pro.
    /// - `subscriptionEnabled == false`: the flags alone decide (the app as before).
    /// - otherwise a flagged feature is unlocked with Pro and locked without it.
    public static func resolved(
        hasPro: Bool,
        subscriptionEnabled: Bool = ReleaseScope.proSubscription,
        flags: Set<ProFeature> = ProFeature.flaggedOn
    ) -> ProFeatures {
        guard subscriptionEnabled else { return ProFeatures(enabled: flags) }
        return hasPro ? ProFeatures(enabled: flags) : ProFeatures(enabled: [], locked: flags)
    }

    /// What this release ships to a user without Pro (the environment default).
    public static let current = ProFeatures.resolved(hasPro: false)

    /// Every Pro feature on (tests, and a Pro user with every flag on).
    public static let allOn = ProFeatures(enabled: Set(ProFeature.allCases))

    /// Whether the user can use `feature` now.
    public func isEnabled(_ feature: ProFeature) -> Bool {
        switch feature {
        case .themeEditor: themeEditor
        case .micronutrients: micronutrients
        case .smartProgression: smartProgression
        case .deepInsights: deepInsights
        case .fasting: fasting
        case .measurements: measurements
        case .customHome: customHome
        }
    }

    /// Whether `feature`'s entry shows with a Pro badge (flag on, no Pro).
    public func isLocked(_ feature: ProFeature) -> Bool { locked.contains(feature) }

    /// What Pro includes in this build — every feature that is on or locked — in a
    /// stable order, for the paywall.
    public var offered: [ProFeature] {
        ProFeature.allCases.filter { isEnabled($0) || isLocked($0) }
    }

    /// The Vitamins & minerals card on Meals: the feature must be available and
    /// switched on by the user in Settings.
    public func showsMicronutrients(enabledByUser: Bool) -> Bool {
        micronutrients && enabledByUser
    }

    /// The fasting card on Home: the feature must be available and left on by the
    /// user under Settings → What to show (on by default).
    public func showsFasting(enabledByUser: Bool) -> Bool {
        fasting && enabledByUser
    }

    /// The theme actually applied. A saved Custom theme is only used while the
    /// editor is available; otherwise the app falls back to Classic.
    public func effectiveThemePresetId(_ stored: String) -> String {
        if stored == ThemePreset.customId && !themeEditor { return ThemePreset.classicId }
        return stored
    }
}
