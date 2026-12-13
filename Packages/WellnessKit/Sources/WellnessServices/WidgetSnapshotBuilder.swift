import Foundation
import WellnessModels

/// Builds the `WidgetSnapshot` from plain values (WID-1). Pure: every query takes
/// `now`, nothing reads the clock or a store, so the numbers are unit-testable.
public enum WidgetSnapshotBuilder {
    /// How many upcoming events the widgets carry.
    public static let maxEvents = 5

    public struct Input: Sendable {
        /// Meals from (at least) the start of this week through today.
        public var meals: [Meal]
        /// Recent sessions (enough history for the streak).
        public var sessions: [WorkoutSession]
        /// Sleep entries from (at least) the start of this week.
        public var sleep: [SleepEntry]
        /// Calendar occurrences per day (the calendar store's occurrence
        /// logic: skipped omitted, per-day completion applied), today onward.
        public var upcoming: [LocalDate: [ScheduledEvent]]
        public var targets: EffectiveTargets
        /// Water days (W3) and the goal; a nil goal means water tracking is off.
        public var water: [WaterDay]
        public var waterGoal: Int?

        public init(
            meals: [Meal] = [], sessions: [WorkoutSession] = [], sleep: [SleepEntry] = [],
            upcoming: [LocalDate: [ScheduledEvent]] = [:],
            targets: EffectiveTargets,
            water: [WaterDay] = [], waterGoal: Int? = nil
        ) {
            self.meals = meals; self.sessions = sessions; self.sleep = sleep
            self.upcoming = upcoming; self.targets = targets
            self.water = water; self.waterGoal = waterGoal
        }
    }

    public static func build(_ input: Input, now: Date, calendar: Calendar = .wellnessGregorian) -> WidgetSnapshot {
        let today = LocalDate(now, calendar: calendar)
        let todayMeals = input.meals.filter { $0.date == today.intValue }

        return WidgetSnapshot(
            todayKcal: todayMeals.reduce(0) { $0 + $1.totalKcal },
            kcalGoal: input.targets.kcal,
            todayProtein: todayMeals.reduce(0) { $0 + $1.totalProtein },
            proteinGoal: input.targets.protein,
            todayCarbs: todayMeals.reduce(0) { $0 + $1.totalCarbs },
            todayFat: todayMeals.reduce(0) { $0 + $1.totalFat },
            workoutStreak: workoutStreak(sessions: input.sessions, today: today, calendar: calendar),
            lastWorkoutDate: input.sessions.compactMap(\.endedAt).max(),
            nextEvents: nextEvents(input.upcoming, now: now, calendar: calendar),
            weekAdherence: weekAdherence(input, today: today, calendar: calendar),
            updatedAt: now,
            waterGlasses: input.waterGoal == nil
                ? nil : input.water.first { $0.date == today }?.glasses ?? 0,
            waterGoal: input.waterGoal
        )
    }

    // MARK: - Pieces

    /// Sunday of `day`'s week.
    public static func weekStart(of day: LocalDate, calendar: Calendar = .wellnessGregorian) -> LocalDate {
        day.adding(days: -(day.weekday(calendar: calendar) - 1), calendar: calendar)
    }

    /// Consecutive days with a finished workout, ending today, or yesterday when
    /// today's is still to come (the streak is alive until a full day is missed).
    public static func workoutStreak(
        sessions: [WorkoutSession], today: LocalDate, calendar: Calendar = .wellnessGregorian
    ) -> Int {
        let days = Set(sessions.filter { $0.endedAt != nil }.map { LocalDate($0.startedAt, calendar: calendar) })
        var cursor = days.contains(today) ? today : today.adding(days: -1, calendar: calendar)
        var streak = 0
        while days.contains(cursor) {
            streak += 1
            cursor = cursor.adding(days: -1, calendar: calendar)
        }
        return streak
    }

    /// Seven entries, Sunday first (`dayOfWeek` 1 = Sunday), for the week
    /// containing `today`. Days after today are empty.
    public static func weekAdherence(
        _ input: Input, today: LocalDate, calendar: Calendar = .wellnessGregorian
    ) -> [WidgetDayStatus] {
        let start = weekStart(of: today, calendar: calendar)
        let mealDays = Set(input.meals.map(\.date))
        let workoutDays = Set(input.sessions.filter { $0.endedAt != nil }
            .map { LocalDate($0.startedAt, calendar: calendar).intValue })
        // A night belongs to the day it ended on (the morning it was logged).
        let sleepDays = Set(input.sleep.compactMap(\.endedAt).map { LocalDate($0, calendar: calendar).intValue })
        return (0..<7).map { offset in
            let day = start.adding(days: offset, calendar: calendar)
            let key = day.intValue
            return WidgetDayStatus(
                dayOfWeek: offset + 1,
                mealsLogged: mealDays.contains(key),
                workoutDone: workoutDays.contains(key),
                sleepLogged: sleepDays.contains(key)
            )
        }
    }

    /// The next not-yet-done occurrences at or after `now`, soonest first.
    public static func nextEvents(
        _ upcoming: [LocalDate: [ScheduledEvent]], now: Date, calendar: Calendar = .wellnessGregorian
    ) -> [WidgetEvent] {
        var result: [WidgetEvent] = []
        for (day, events) in upcoming {
            for event in events where event.status != .completed {
                let time = calendar.dateComponents([.hour, .minute], from: event.scheduledAt)
                var parts = DateComponents(year: day.year, month: day.month, day: day.day)
                parts.hour = time.hour; parts.minute = time.minute
                guard let at = calendar.date(from: parts), at >= now else { continue }
                result.append(WidgetEvent(
                    id: "\(event.id)|\(day)", title: event.title, type: event.type.rawValue, scheduledAt: at))
            }
        }
        return Array(result.sorted { ($0.scheduledAt, $0.id) < ($1.scheduledAt, $1.id) }.prefix(maxEvents))
    }
}
