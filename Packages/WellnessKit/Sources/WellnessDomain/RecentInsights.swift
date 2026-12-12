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
        snapshot: AnalyticsSnapshot, targets: GoalTargets, now: Date, calendar: Calendar = .current
    ) -> [Insight] {
        let view = AnalyticsView.compute(
            range: window(now: now, calendar: calendar), bucket: .day, targets: targets, snapshot: snapshot)
        return generateInsights(view)
    }
}

/// The keys `generateInsights` writes into `Insight.values`.
public enum InsightValue: String, Sendable, CaseIterable {
    case weight, days, sessions, e1rm, actual, goal, direction, drop, nights, sets
}

extension Insight {
    public func value(_ key: InsightValue) -> Double { values[key.rawValue] ?? 0 }
}
