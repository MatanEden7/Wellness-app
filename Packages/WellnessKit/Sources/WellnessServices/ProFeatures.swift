import Foundation
import WellnessModels

/// Which paid (Pro) features this build shows. Built from the `pro…` flags in
/// `ReleaseScope`; views read it from the environment (`\.proFeatures`) so tests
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

    public init(themeEditor: Bool, micronutrients: Bool, smartProgression: Bool = false, deepInsights: Bool = false) {
        self.themeEditor = themeEditor
        self.micronutrients = micronutrients
        self.smartProgression = smartProgression
        self.deepInsights = deepInsights
    }

    /// What this release ships.
    public static let current = ProFeatures(
        themeEditor: ReleaseScope.proThemeEditor,
        micronutrients: ReleaseScope.proMicronutrients,
        smartProgression: ReleaseScope.proSmartProgression,
        deepInsights: ReleaseScope.proDeepInsights
    )

    /// Every Pro feature on (tests, and later a Pro user).
    public static let allOn = ProFeatures(themeEditor: true, micronutrients: true, smartProgression: true, deepInsights: true)

    /// The Vitamins & minerals card on Meals: the feature must be available and
    /// switched on by the user in Settings.
    public func showsMicronutrients(enabledByUser: Bool) -> Bool {
        micronutrients && enabledByUser
    }

    /// The theme actually applied. A saved Custom theme is only used while the
    /// editor is available; otherwise the app falls back to Classic.
    public func effectiveThemePresetId(_ stored: String) -> String {
        if stored == ThemePreset.customId && !themeEditor { return ThemePreset.classicId }
        return stored
    }
}
