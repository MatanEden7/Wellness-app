import Foundation
import WellnessModels

/// L12: what a share card shows. Built on the device; the image carries no link,
/// account or tracking parameter. Calories and body weight are in the numbers but the
/// card shows them only when the user switches them on in the share preview.
public enum ShareCard: Equatable, Sendable {
    case week(WeeklyShareStats)
    /// One new personal best: the exercise and its best set this session, as shown.
    case personalBest(exercise: String, detail: String)
}

/// The last seven days for the share card: workouts, new personal bests and days
/// logged, plus the optional calorie average and weight change.
public struct WeeklyShareStats: Equatable, Sendable {
    public let workouts: Int
    /// New personal bests set by sessions in the week (one per exercise per session).
    public let personalBests: Int
    public let loggedDays: Int
    /// Mean kcal over complete days, rounded to 10; nil with fewer than two.
    public let averageKcal: Int?
    /// Last weigh-in of the week minus the first, rounded to 0.1 kg.
    public let weightChangeKg: Double?

    public init(workouts: Int, personalBests: Int, loggedDays: Int, averageKcal: Int?, weightChangeKg: Double?) {
        self.workouts = workouts
        self.personalBests = personalBests
        self.loggedDays = loggedDays
        self.averageKcal = averageKcal
        self.weightChangeKg = weightChangeKg
    }

    /// Seven whole local days ending with `today`'s day.
    public static func lastWeek(endingOn today: Date, calendar: Calendar = .current) -> DateRange {
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: today)) ?? today
        let start = calendar.date(byAdding: .day, value: -7, to: end) ?? end
        return DateRange(start, end)
    }

    /// `snapshot` covers at least `week`; `sessions` is the whole workout history, so
    /// a personal best is measured against every earlier session.
    public static func compute(
        snapshot: AnalyticsSnapshot, sessions: [WorkoutSession], week: DateRange,
        targets: GoalTargets = GoalTargets(), calendar: Calendar = .current
    ) -> WeeklyShareStats {
        let view = AnalyticsView.compute(range: week, bucket: .day, targets: targets, snapshot: snapshot)
        let inWeek = sessions.filter { $0.isCompleted && week.contains($0.startedAt) }
        let records = inWeek.reduce(0) { $0 + SessionRecap.of($1, history: sessions).personalBests.count }

        var averageKcal: Int?
        if view.completeCalories.observedCount >= WeeklySummary.minCompleteDays,
           let mean = view.completeCalories.average {
            averageKcal = Int((mean / 10).rounded()) * 10
        }
        var weightChange: Double?
        if view.bodyWeight.observedCount >= 2, let first = view.bodyWeight.earliest, let last = view.bodyWeight.latest {
            weightChange = ((last - first) * 10).rounded() / 10
        }
        return WeeklyShareStats(
            workouts: inWeek.count,
            personalBests: records,
            loggedDays: snapshot.loggedDays(calendar: calendar).filter(week.contains).count,
            averageKcal: averageKcal,
            weightChangeKg: weightChange)
    }
}
