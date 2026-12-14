import Foundation
import WellnessModels

public extension WatchGlance {
    /// The Watch's glance from the widget snapshot as it reads at `now` (pending widget
    /// taps included): the same numbers as the iPhone widgets. A hidden area shows
    /// nothing on the Watch either.
    init(snapshot: WidgetSnapshot, now: Date, applied: [String] = [],
         language: String? = ReleaseScope.fixedLanguage?.rawValue) {
        let s = snapshot.resolved(at: now)
        let meals = s.shows(.meals)
        let next = s.shows(.workouts) ? s.nextWorkouts?.first { $0.scheduledAt > now } : nil
        self.init(
            kcal: meals ? Int(s.todayKcal.rounded()) : 0,
            kcalGoal: meals ? Int(s.kcalGoal.rounded()) : 0,
            water: s.showsWater ? s.waterGlasses : nil,
            waterGoal: s.showsWater ? s.waterGoal : nil,
            fastStartedAt: s.fasting?.active?.startedAt,
            fastTargetMinutes: s.fasting?.active?.targetMinutes,
            nextWorkoutTitle: next?.title,
            nextWorkoutAt: next?.scheduledAt,
            updatedAt: now,
            fastNextTargetMinutes: s.fasting?.nextTargetMinutes,
            favorites: meals
                ? (s.favoriteMeals ?? []).prefix(WatchGlance.maxFavorites).map {
                    WatchGlance.Favorite(id: $0.id, name: $0.name, kcal: Int($0.kcal.rounded()))
                }
                : nil,
            applied: applied.isEmpty ? nil : applied,
            language: language)
    }
}

/// How a new glance goes to the Watch (§25 Watch). The application context always
/// carries the latest (the Watch reads it when it next wakes). When the Watch can't be
/// reached and a complication is on the face, `transferCurrentComplicationUserInfo`
/// wakes it — but iOS allows only ~50 a day, so: only for a real change, at most every
/// 30 minutes, and the last few kept for a fast starting or stopping.
public struct WatchDeliveryPlan: Equatable, Sendable {
    public var context: Bool
    public var complication: Bool

    public init(context: Bool, complication: Bool) {
        self.context = context
        self.complication = complication
    }
}

public enum WatchDelivery {
    public static let complicationGap: TimeInterval = 30 * 60
    /// Transfers kept back for a fast starting / stopping.
    public static let reserve = 5

    public static func plan(
        _ glance: WatchGlance, lastSent: WatchGlance?, lastComplicationAt: Date?, now: Date,
        reachable: Bool, complicationEnabled: Bool, remainingTransfers: Int
    ) -> WatchDeliveryPlan {
        var a = glance, b = lastSent
        a.updatedAt = .distantPast; b?.updatedAt = .distantPast
        let changed = a != b
        guard changed else { return WatchDeliveryPlan(context: false, complication: false) }
        let fastChanged = glance.fastStartedAt != lastSent?.fastStartedAt
        let rested = lastComplicationAt.map { now.timeIntervalSince($0) >= complicationGap } ?? true
        let complication = !reachable && complicationEnabled && remainingTransfers > 0
            && (fastChanged || (remainingTransfers > reserve && rested))
        return WatchDeliveryPlan(context: true, complication: complication)
    }
}
