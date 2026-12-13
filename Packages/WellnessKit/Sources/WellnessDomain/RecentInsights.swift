import Foundation
import WellnessModels

extension AnalyticsSnapshot {
    /// Builds the analytics input from the app's stored records.
    ///
    /// Only completed workouts and completed sleep count: an in-progress session or a
    /// running sleep timer has no duration yet. Weights only count for loaded
    /// (`kg`) exercises; bodyweight, band and timed sets carry no load.
    public init(
        meals: [Meal],
        sessions: [WorkoutSession],
        sleep: [SleepEntry],
        weighIns: [BodyWeightEntry],
        exercises: [Exercise]
    ) {
        var byDay: [Int: DailyNutrition] = [:]
        for meal in meals {
            var day = byDay[meal.date]
                ?? DailyNutrition(dateInt: meal.date, kcal: 0, protein: 0, carbs: 0, fat: 0, logged: true, mealCount: 0)
            day.mealCount = (day.mealCount ?? 0) + 1
            day.kcal += meal.totalKcal
            day.protein += meal.totalProtein
            day.carbs += meal.totalCarbs
            day.fat += meal.totalFat
            byDay[meal.date] = day
        }

        let loaded = Set(exercises.filter { (ExerciseUnit(legacy: $0.unit) ?? .kg).isLoaded }.map(\.id))
        let training = sessions.compactMap { s -> TrainingSession? in
            guard let duration = s.duration else { return nil }
            return TrainingSession(
                id: s.id, startedAt: s.startedAt, duration: duration,
                sets: s.sets.map {
                    TrainingSet(exerciseId: $0.exerciseId, reps: $0.reps,
                                weightKg: loaded.contains($0.exerciseId) ? $0.weight : nil)
                })
        }

        let nights = sleep.compactMap { e -> SleepNight? in
            guard let end = e.endedAt, let hours = e.durationInHours else { return nil }
            return SleepNight(day: end, hours: hours, startedAt: e.startedAt, quality: e.quality)
        }

        self.init(
            nutrition: byDay.values.sorted { $0.dateInt < $1.dateInt },
            sessions: training,
            sleep: nights,
            weighIns: weighIns.map { WeighIn(day: $0.recordedAt, kg: $0.kg) },
            exercises: Dictionary(
                exercises.map { ($0.id, ExerciseRef(id: $0.id, name: $0.name, primaryMuscle: $0.primaryMuscle)) },
                uniquingKeysWith: { a, _ in a })
        )
    }
}

public enum RecentInsights {
    /// How far back the insights look. Four weeks gives a plateau three sessions to
    /// show up while staying "recent"; protein, calorie and sleep checks use the
    /// last 7 days of it.
    public static let windowDays = 28

    /// The window ending with today, whole calendar days.
    public static func window(now: Date, calendar: Calendar = .current) -> DateRange {
        let today = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let start = calendar.date(byAdding: .day, value: -windowDays, to: end) ?? today
        return DateRange(start, end)
    }

    /// The top insights for the last `windowDays` days, independent of whatever range
    /// a chart is showing.
    public static func compute(
        snapshot: AnalyticsSnapshot, targets: GoalTargets, now: Date, calendar: Calendar = .current,
        dismissals: InsightDismissals = InsightDismissals(), deepSnapshot: AnalyticsSnapshot? = nil,
        allowing allowed: (InsightKind) -> Bool = { _ in true }
    ) -> [Insight] {
        let view = AnalyticsView.compute(
            range: window(now: now, calendar: calendar), bucket: .day, targets: targets, snapshot: snapshot)
        // Deep insights (Pro, I-7) join the same ranking, dismissals and cooldown;
        // without a deep snapshot the free card is exactly as before.
        let deep = deepSnapshot.map { DeepInsights.find(snapshot: $0, targets: targets, now: now) } ?? []
        // `allowed` leaves out insights about areas the user hid (L14) before ranking,
        // so the next one moves up into their place.
        return rankInsights((allInsights(view) + deep).filter {
            allowed($0.kind) && !dismissals.isHidden($0, now: now)
        })
    }

    /// How far a new user is from their first insight (I-3). A day counts when it
    /// has something the rules can use: a complete day of meals, a finished
    /// workout or a night of sleep.
    public static func readiness(
        snapshot: AnalyticsSnapshot, targets: GoalTargets, now: Date, calendar: Calendar = .current
    ) -> InsightReadiness {
        let range = window(now: now, calendar: calendar)
        var days = Set<Date>()
        for day in snapshot.nutrition where day.isComplete(calorieGoal: targets.calorieGoal) {
            days.insert(calendar.startOfDay(for: DateHelpers.intToDate(day.dateInt)))
        }
        for session in snapshot.sessions { days.insert(calendar.startOfDay(for: session.startedAt)) }
        for night in snapshot.sleep { days.insert(calendar.startOfDay(for: night.day)) }
        let inWindow = days.filter { range.start <= $0 && $0 < range.endExclusive }
        return InsightReadiness(loggedDays: inWindow.count, neededDays: InsightRules.firstInsightDays)
    }
}

/// Logged days so far against the days the rules need before they can speak.
public struct InsightReadiness: Equatable, Sendable {
    public let loggedDays: Int
    public let neededDays: Int
    public let learningDays: Int

    public init(loggedDays: Int, neededDays: Int, learningDays: Int = InsightRules.learningDays) {
        self.loggedDays = loggedDays
        self.neededDays = neededDays
        self.learningDays = learningDays
    }

    /// Days left before the rules have their minimum data; 0 once they do.
    public var remainingDays: Int { max(0, neededDays - loggedDays) }
    /// Still early: with no insights, show "getting to know you" instead of nothing.
    public var isLearning: Bool { loggedDays < learningDays }
}

/// The keys `generateInsights` writes into `Insight.values`.
public enum InsightValue: String, Sendable, CaseIterable {
    case weight, days, sessions, e1rm, actual, goal, direction, drop, nights, sets
    /// Deep insights (`DeepInsights`).
    case hours, lift, share, change, weeks, rate, weekday
}

extension Insight {
    public func value(_ key: InsightValue) -> Double { values[key.rawValue] ?? 0 }
}
