import Foundation
import WellnessModels

/// The week in three numbers for the Saturday-night notification (W1): workouts,
/// average calories over complete days (the same rule the insights use) and weight
/// change. Built from `AnalyticsView`, so the numbers match the Analytics screen.
///
/// Tone rules live here, not in the copy: a week with almost no logs gets no summary
/// at all, and a calorie average far below target is left out rather than shown next
/// to an upbeat title — the summary never cheers on under-eating.
public struct WeeklySummary: Equatable, Sendable {
    public let workouts: Int
    /// Mean kcal over complete days, rounded to 10; nil with fewer than
    /// `minCompleteDays` complete days or when far below target.
    public let averageKcal: Int?
    /// Last weigh-in of the week minus the first, rounded to 0.1 kg; nil with fewer
    /// than two weigh-in days.
    public let weightChangeKg: Double?
    /// Days with any log: a meal, a workout, a night of sleep or a weigh-in.
    public let loggedDays: Int
    /// The week reached the profile's training days (only when that goal is set).
    public let metWorkoutGoal: Bool

    public init(workouts: Int, averageKcal: Int?, weightChangeKg: Double?, loggedDays: Int, metWorkoutGoal: Bool) {
        self.workouts = workouts
        self.averageKcal = averageKcal
        self.weightChangeKg = weightChangeKg
        self.loggedDays = loggedDays
        self.metWorkoutGoal = metWorkoutGoal
    }

    /// Fewer logged days than this is "almost no logs": no summary that week.
    public static let minLoggedDays = 3
    /// An average needs at least this many complete days to mean anything.
    public static let minCompleteDays = 2
    /// Below this share of the calorie target the average is left out.
    public static let lowIntakeShare = 0.7

    /// The Sunday-to-Saturday week that `saturday` ends, as whole local days.
    public static func week(endingOn saturday: Date, calendar: Calendar = .current) -> DateRange {
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: saturday))
            ?? saturday
        let start = calendar.date(byAdding: .day, value: -7, to: end) ?? end
        return DateRange(start, end)
    }

    /// The summary for `week`, or nil when there is too little to say.
    public static func compute(
        snapshot: AnalyticsSnapshot, targets: GoalTargets, week: DateRange, calendar: Calendar = .current
    ) -> WeeklySummary? {
        let view = AnalyticsView.compute(range: week, bucket: .day, targets: targets, snapshot: snapshot)

        var days = Set<Date>()
        for day in snapshot.nutrition where day.logged {
            days.insert(calendar.startOfDay(for: DateHelpers.intToDate(day.dateInt)))
        }
        for session in snapshot.sessions { days.insert(calendar.startOfDay(for: session.startedAt)) }
        for night in snapshot.sleep { days.insert(calendar.startOfDay(for: night.day)) }
        for weighIn in snapshot.weighIns { days.insert(calendar.startOfDay(for: weighIn.day)) }
        let loggedDays = days.filter(week.contains).count
        guard loggedDays >= minLoggedDays else { return nil }

        let workouts = Int(view.sessionCount.total ?? 0)

        var averageKcal: Int?
        if view.completeCalories.observedCount >= minCompleteDays, let mean = view.completeCalories.average {
            let farBelow = (targets.calorieGoal ?? 0) > 0 && mean < (targets.calorieGoal ?? 0) * lowIntakeShare
            if !farBelow { averageKcal = Int((mean / 10).rounded()) * 10 }
        }

        var weightChange: Double?
        if view.bodyWeight.observedCount >= 2, let first = view.bodyWeight.earliest, let last = view.bodyWeight.latest {
            weightChange = ((last - first) * 10).rounded() / 10
        }

        guard workouts > 0 || averageKcal != nil || weightChange != nil else { return nil }
        return WeeklySummary(
            workouts: workouts, averageKcal: averageKcal, weightChangeKg: weightChange,
            loggedDays: loggedDays,
            metWorkoutGoal: targets.trainingDaysPerWeek > 0 && workouts >= targets.trainingDaysPerWeek
        )
    }
}
