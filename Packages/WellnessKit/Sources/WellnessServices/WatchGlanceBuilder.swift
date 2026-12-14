import Foundation
import WellnessModels

public extension WatchGlance {
    /// The Watch's glance from the widget snapshot as it reads at `now` (pending widget
    /// taps included): the same numbers as the iPhone widgets. A hidden area shows
    /// nothing on the Watch either.
    init(snapshot: WidgetSnapshot, now: Date) {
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
            updatedAt: now)
    }
}
