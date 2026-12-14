import Foundation
import WellnessModels
import WellnessDomain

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
        /// Today's steps from Apple Health (nil = Health off or no data).
        public var steps: Int?
        /// Weigh-ins (any order); the latest and the last 30 days are used.
        public var weights: [BodyWeightEntry]
        public var sleepGoalHours: Double?
        /// Fasting, when it is on for this user (Pro F5): the running fast (nil = none)
        /// and the planned length of the next one. nil = fasting off.
        public var fastingActive: FastingSession?
        public var fastingNextTargetMinutes: Int?
        /// Apple Health: connected, and today's summary.
        public var healthConnected: Bool
        public var activeEnergyKcal: Double?
        public var heartRate: Double?
        /// The top insight, already in words.
        public var insight: String?
        /// For the favourite-meals widget: the user's meal templates and the foods behind them.
        public var templates: [MealTemplate]
        public var foods: [String: FoodItem]
        /// Meal id → the template it was logged from (`MealTemplateLinks`).
        public var templateLinks: [String: String]

        public init(
            meals: [Meal] = [], sessions: [WorkoutSession] = [], sleep: [SleepEntry] = [],
            upcoming: [LocalDate: [ScheduledEvent]] = [:],
            targets: EffectiveTargets,
            water: [WaterDay] = [], waterGoal: Int? = nil,
            steps: Int? = nil, weights: [BodyWeightEntry] = [], sleepGoalHours: Double? = nil,
            fastingActive: FastingSession? = nil, fastingNextTargetMinutes: Int? = nil,
            healthConnected: Bool = false, activeEnergyKcal: Double? = nil, heartRate: Double? = nil,
            insight: String? = nil,
            templates: [MealTemplate] = [], foods: [String: FoodItem] = [:],
            templateLinks: [String: String] = [:]
        ) {
            self.meals = meals; self.sessions = sessions; self.sleep = sleep
            self.upcoming = upcoming; self.targets = targets
            self.water = water; self.waterGoal = waterGoal
            self.steps = steps; self.weights = weights; self.sleepGoalHours = sleepGoalHours
            self.fastingActive = fastingActive; self.fastingNextTargetMinutes = fastingNextTargetMinutes
            self.healthConnected = healthConnected; self.activeEnergyKcal = activeEnergyKcal
            self.heartRate = heartRate; self.insight = insight
            self.templates = templates; self.foods = foods; self.templateLinks = templateLinks
        }
    }

    public static func build(_ input: Input, now: Date, calendar: Calendar = .wellnessGregorian) -> WidgetSnapshot {
        let today = LocalDate(now, calendar: calendar)
        let todayMeals = input.meals.filter { $0.date == today.intValue }
        let night = Self.lastNight(input.sleep, today: today, calendar: calendar)
        let latestWeight = input.weights.max { $0.recordedAt < $1.recordedAt }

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
            waterGoal: input.waterGoal,
            steps: input.steps,
            lastNightMinutes: night?.minutes,
            lastNightEndedAt: night?.endedAt,
            sleepGoalHours: input.sleepGoalHours,
            weightKg: latestWeight?.kg,
            weightRecordedAt: latestWeight?.recordedAt,
            weightTrend: weightTrend(input.weights, now: now, calendar: calendar),
            nextWorkouts: Array(nextEvents(workoutsOnly(input.upcoming), now: now, calendar: calendar)
                .prefix(maxNextWorkouts)),
            todayWorkoutsDone: input.sessions.filter {
                $0.endedAt != nil && LocalDate($0.startedAt, calendar: calendar) == today
            }.count,
            todayWorkoutsPlanned: (input.upcoming[today] ?? []).filter { $0.type == .workout }.count,
            fasting: input.fastingNextTargetMinutes.map { next in
                WidgetFasting(
                    active: input.fastingActive.flatMap { $0.isActive
                        ? WidgetFasting.Active(startedAt: $0.startedAt, targetMinutes: $0.targetMinutes) : nil },
                    nextTargetMinutes: next)
            },
            healthConnected: input.healthConnected,
            activeEnergyKcal: input.healthConnected ? input.activeEnergyKcal : nil,
            heartRate: input.healthConnected ? input.heartRate : nil,
            todayEventsDone: (input.upcoming[today] ?? []).filter { $0.status == .completed }.count,
            todayEventsTotal: (input.upcoming[today] ?? []).count,
            insight: input.insight,
            favoriteMeals: favoriteMeals(input.templates, meals: input.meals, foods: input.foods,
                                         links: input.templateLinks)
        )
    }

    /// How many meals the favourite-meals widget carries (large shows 4, medium 3).
    public static let maxFavoriteMeals = 4

    /// Favourite templates first, then the ones logged most this week, then the newest;
    /// only templates with food behind them. A meal counts for the template `links`
    /// records it came from (`MealTemplateLinks`); a meal logged before links existed
    /// counts for the templates named like it (both stored names, same language).
    public static func favoriteMeals(
        _ templates: [MealTemplate], meals: [Meal], foods: [String: FoodItem],
        links: [String: String] = [:]
    ) -> [WidgetFavoriteMeal] {
        let templateIds = Set(templates.map(\.id))
        var counts: [String: Int] = [:]
        for meal in meals {
            if let id = links[meal.id], templateIds.contains(id) {
                counts[id, default: 0] += 1
            } else if links[meal.id] == nil {
                for t in templates where t.name == meal.name { counts[t.id, default: 0] += 1 }
            }
        }
        let ranked = templates.filter { $0.origin != .recipe }.sorted {
            if $0.isFavorite != $1.isFavorite { return $0.isFavorite }
            let a = counts[$0.id] ?? 0, b = counts[$1.id] ?? 0
            if a != b { return a > b }
            return $0.updatedAt > $1.updatedAt
        }
        var result: [WidgetFavoriteMeal] = []
        for template in ranked {
            guard template.isFavorite || counts[template.id] != nil else { continue }
            let macros = template.items.compactMap { item in
                foods[item.foodId].map { FoodNutritionMath.computeMacros($0, storedQuantity: item.amount) }
            }
            guard !macros.isEmpty else { continue }
            result.append(WidgetFavoriteMeal(
                id: template.id, name: template.name,
                kcal: macros.reduce(0) { $0 + $1.kcal }.rounded(),
                protein: macros.reduce(0) { $0 + $1.protein }.rounded(),
                carbs: macros.reduce(0) { $0 + $1.carbs }.rounded(),
                fat: macros.reduce(0) { $0 + $1.fat }.rounded()))
            if result.count == maxFavoriteMeals { break }
        }
        return result
    }

    /// How many upcoming workouts the "next workout" widget carries (it shows the
    /// first; the rest keep it right after one starts without the app running).
    public static let maxNextWorkouts = 3
    /// Days of weigh-ins in the weight-trend widget.
    public static let weightTrendDays = 30

    /// The night that ended today, if any (the latest one).
    static func lastNight(_ sleep: [SleepEntry], today: LocalDate, calendar: Calendar) -> (minutes: Int, endedAt: Date)? {
        let ended = sleep.compactMap { entry -> (Int, Date)? in
            guard let end = entry.endedAt, LocalDate(end, calendar: calendar) == today else { return nil }
            return (max(Int(end.timeIntervalSince(entry.startedAt) / 60), 0), end)
        }
        return ended.max { $0.1 < $1.1 }.map { (minutes: $0.0, endedAt: $0.1) }
    }

    /// Weigh-ins from the last `weightTrendDays` days, oldest first, the day's last one
    /// per day (so the snapshot stays small however often someone weighs in); nil when none.
    public static func weightTrend(
        _ weights: [BodyWeightEntry], now: Date, calendar: Calendar = .wellnessGregorian
    ) -> [WidgetWeightPoint]? {
        let cutoff = now.addingTimeInterval(-Double(weightTrendDays) * 86_400)
        let latestPerDay = Dictionary(
            weights.filter { $0.recordedAt >= cutoff && $0.recordedAt <= now }
                .map { (LocalDate($0.recordedAt, calendar: calendar), $0) },
            uniquingKeysWith: { $0.recordedAt >= $1.recordedAt ? $0 : $1 })
        let points = latestPerDay.values.sorted { $0.recordedAt < $1.recordedAt }
            .map { WidgetWeightPoint(date: $0.recordedAt, kg: $0.kg) }
        return points.isEmpty ? nil : points
    }

    static func workoutsOnly(_ upcoming: [LocalDate: [ScheduledEvent]]) -> [LocalDate: [ScheduledEvent]] {
        upcoming.mapValues { $0.filter { $0.type == .workout } }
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
