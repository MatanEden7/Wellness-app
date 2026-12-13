import Foundation
import WellnessModels

/// One month's figures for the monthly report (I-7, Pro).
public struct MonthStats: Equatable, Sendable {
    public var workouts: Int
    public var trainingMinutes: Double
    /// Exercises whose best top set (estimated 1RM) this month beat every earlier one.
    public var recordExerciseIds: [String]
    /// Intake is averaged over complete days only (`DailyNutrition.isComplete`).
    public var completeDays: Int
    public var averageKcal: Double?
    public var averageProtein: Double?
    public var sleepNights: Int
    public var averageSleepHours: Double?
    /// Last weigh-in of the month minus the first; nil with fewer than two.
    public var weightChangeKg: Double?
    public var latestWeightKg: Double?

    public init(
        workouts: Int = 0, trainingMinutes: Double = 0, recordExerciseIds: [String] = [],
        completeDays: Int = 0, averageKcal: Double? = nil, averageProtein: Double? = nil,
        sleepNights: Int = 0, averageSleepHours: Double? = nil,
        weightChangeKg: Double? = nil, latestWeightKg: Double? = nil
    ) {
        self.workouts = workouts
        self.trainingMinutes = trainingMinutes
        self.recordExerciseIds = recordExerciseIds
        self.completeDays = completeDays
        self.averageKcal = averageKcal
        self.averageProtein = averageProtein
        self.sleepNights = sleepNights
        self.averageSleepHours = averageSleepHours
        self.weightChangeKg = weightChangeKg
        self.latestWeightKg = latestWeightKg
    }

    /// Nothing logged at all.
    public var isEmpty: Bool {
        workouts == 0 && completeDays == 0 && sleepNights == 0 && latestWeightKg == nil
    }
}

/// A short, positive line at the top of the report. Only good news is listed;
/// eating less is never one of them.
public enum MonthlyHighlight: Equatable, Sendable {
    /// More workouts than last month (the difference).
    case moreWorkouts(Int)
    /// New personal records this month.
    case records(Int)
    /// More fully logged days than last month (the difference).
    case moreCompleteDays(Int)
    /// More sleep on average than last month (the difference, in hours).
    case moreSleep(Double)
    /// Weight moved toward the goal at a healthy pace (the change, kg).
    case weightTowardGoal(Double)
    /// Weight held within a kilo, for a maintenance goal.
    case weightSteady
}

public struct MonthlyReport: Equatable, Sendable {
    /// The month, first day to the first day of the next.
    public let month: DateRange
    public let current: MonthStats
    public let previous: MonthStats
    public let highlights: [MonthlyHighlight]
    /// The top deep insights over the twelve weeks ending with the month (or today).
    public let insights: [Insight]

    /// The calendar month containing `date`.
    public static func month(containing date: Date, calendar: Calendar = .wellnessGregorian) -> DateRange {
        let interval = calendar.dateInterval(of: .month, for: date)
        let start = interval?.start ?? calendar.startOfDay(for: date)
        return DateRange(start, interval?.end ?? start)
    }

    /// The month before `month`.
    public static func previous(_ month: DateRange, calendar: Calendar = .wellnessGregorian) -> DateRange {
        let start = calendar.date(byAdding: .month, value: -1, to: month.start) ?? month.start
        return DateRange(start, month.start)
    }

    /// What the report needs read: twelve weeks before the month (the deep insights'
    /// window) through the month's end. Covers the previous month too.
    public static func dataRange(for month: DateRange, calendar: Calendar = .wellnessGregorian) -> DateRange {
        let prev = previous(month, calendar: calendar)
        let deepStart = calendar.date(byAdding: .day, value: -DeepInsightRules.windowDays, to: month.endExclusive)
            ?? prev.start
        return DateRange(min(prev.start, deepStart), month.endExclusive)
    }

    /// Builds the report for `month`. `snapshot` should cover `dataRange(for:)`;
    /// `history` is every finished workout ever, the baseline for records.
    public static func compute(
        month: DateRange, snapshot: AnalyticsSnapshot, history: [TrainingSession],
        targets: GoalTargets, now: Date, calendar: Calendar = .wellnessGregorian
    ) -> MonthlyReport {
        let prev = previous(month, calendar: calendar)
        let current = stats(month, snapshot: snapshot, history: history, targets: targets, calendar: calendar)
        let before = stats(prev, snapshot: snapshot, history: history, targets: targets, calendar: calendar)
        // The deep window ends with the month, or today while the month is running.
        let lastDay = calendar.date(byAdding: .day, value: -1, to: month.endExclusive) ?? month.start
        let deepNow = min(now, lastDay)
        let deep = rankInsights(DeepInsights.find(snapshot: snapshot, targets: targets, now: deepNow, calendar: calendar))
        return MonthlyReport(
            month: month, current: current, previous: before,
            highlights: highlights(current, before, targets: targets, month: month, calendar: calendar),
            insights: deep)
    }

    static func stats(
        _ range: DateRange, snapshot: AnalyticsSnapshot, history: [TrainingSession],
        targets: GoalTargets, calendar: Calendar
    ) -> MonthStats {
        let sessions = snapshot.sessions.filter { range.contains($0.startedAt) }
        let complete = snapshot.nutrition.filter {
            $0.isComplete(calorieGoal: targets.calorieGoal)
                && range.contains(DeepData.date($0.dateInt, calendar: calendar))
        }
        let nights = snapshot.sleep.filter { range.contains($0.day) }
        let weights = snapshot.weighIns.filter { range.contains($0.day) }.sorted { $0.day < $1.day }
        return MonthStats(
            workouts: sessions.count,
            trainingMinutes: sessions.reduce(0) { $0 + $1.duration } / 60,
            recordExerciseIds: records(in: range, history: history + snapshot.sessions),
            completeDays: complete.count,
            averageKcal: complete.isEmpty ? nil : DeepInsights.mean(complete.map(\.kcal)),
            averageProtein: complete.isEmpty ? nil : DeepInsights.mean(complete.map(\.protein)),
            sleepNights: nights.count,
            averageSleepHours: nights.isEmpty ? nil : DeepInsights.mean(nights.map(\.hours)),
            weightChangeKg: weights.count >= 2 ? weights.last!.kg - weights.first!.kg : nil,
            latestWeightKg: weights.last?.kg)
    }

    /// Exercises whose best top set inside `range` beat their best before it. A first
    /// ever session is not a record: there is nothing to beat yet.
    static func records(in range: DateRange, history: [TrainingSession]) -> [String] {
        var seen = Set<String>()
        var before: [String: Double] = [:]
        var inside: [String: Double] = [:]
        for session in history where session.startedAt < range.endExclusive {
            guard seen.insert(session.id).inserted else { continue }
            for set in session.sets {
                guard let w = set.weightKg, w > 0, set.reps > 0 else { continue }
                let e = estimatedOneRepMax(w, reps: set.reps)
                if session.startedAt < range.start {
                    before[set.exerciseId] = max(before[set.exerciseId] ?? 0, e)
                } else {
                    inside[set.exerciseId] = max(inside[set.exerciseId] ?? 0, e)
                }
            }
        }
        return inside.filter { id, best in (before[id].map { best > $0 }) ?? false }.keys.sorted()
    }

    static func highlights(
        _ now: MonthStats, _ before: MonthStats, targets: GoalTargets, month: DateRange, calendar: Calendar
    ) -> [MonthlyHighlight] {
        var out: [MonthlyHighlight] = []
        if !now.recordExerciseIds.isEmpty { out.append(.records(now.recordExerciseIds.count)) }
        if now.workouts > before.workouts { out.append(.moreWorkouts(now.workouts - before.workouts)) }
        if now.completeDays > before.completeDays { out.append(.moreCompleteDays(now.completeDays - before.completeDays)) }
        if let a = now.averageSleepHours, let b = before.averageSleepHours, a - b >= 0.25 {
            out.append(.moreSleep(a - b))
        }
        if let change = now.weightChangeKg, let kg = now.latestWeightKg {
            let days = month.endExclusive.timeIntervalSince(month.start) / 86_400
            let weeks = max(1, days / 7)
            switch WeightGoalDirection(goal: targets.profileGoal) {
            case .down:
                // Never praise losing faster than 1% of body weight a week.
                if change < 0, -change / weeks <= kg * DeepInsightRules.maxPraisedLossShare {
                    out.append(.weightTowardGoal(change))
                }
            case .up:
                if change > 0 { out.append(.weightTowardGoal(change)) }
            case .hold:
                if abs(change) <= 1 { out.append(.weightSteady) }
            }
        }
        return out
    }
}
