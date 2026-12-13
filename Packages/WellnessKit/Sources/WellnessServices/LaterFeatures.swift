import Foundation

/// Free features built ahead of their release and hidden behind a `ReleaseScope`
/// flag until switched on (`docs/FEATURE_BRIEFS.md` "FF"). Views read it from the
/// environment (`\.laterFeatures`) so tests can host a screen with a feature on
/// without changing the shipped flags. Off hides the entry points only — code,
/// strings, stored data and tests stay.
public struct LaterFeatures: Equatable, Sendable {
    /// Water tracking (`ReleaseScope.showsWaterTracking`, W3).
    public var waterTracking: Bool
    /// Nutrition-label photo (`ReleaseScope.showsLabelScan`, Q5).
    public var labelScan: Bool

    public init(waterTracking: Bool, labelScan: Bool) {
        self.waterTracking = waterTracking
        self.labelScan = labelScan
    }

    /// What this release ships.
    public static let current = LaterFeatures(
        waterTracking: ReleaseScope.showsWaterTracking,
        labelScan: ReleaseScope.showsLabelScan
    )

    /// Every feature on (tests, the screenshot tour).
    public static let allOn = LaterFeatures(waterTracking: true, labelScan: true)

    /// The water tile and widget line: built in, and switched on by the user in Settings.
    public func showsWater(enabledByUser: Bool) -> Bool { waterTracking && enabledByUser }
}
