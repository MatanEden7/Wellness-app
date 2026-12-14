import Foundation
import WellnessModels

public struct WidgetSnapshot: Codable, Sendable, Equatable {
    public var todayKcal: Double
    public var kcalGoal: Double
    public var todayProtein: Double
    public var proteinGoal: Double
    public var todayCarbs: Double
    public var todayFat: Double
    public var workoutStreak: Int
    public var lastWorkoutDate: Date?
    public var nextEvents: [WidgetEvent]
    public var weekAdherence: [WidgetDayStatus]
    public var updatedAt: Date
    /// Glasses of water today (W3); nil when water tracking is off, so the widget
    /// hides the line. Optional, so snapshots saved before it still decode.
    public var waterGlasses: Int?
    public var waterGoal: Int?
    /// `AppArea` raw values the user hid (L14); nil = everything shown. Optional, so
    /// snapshots saved before it still decode.
    public var hiddenAreas: [String]?

    // Home Screen widgets for every Home card (§25). All optional, so snapshots
    // saved before them still decode; nil = nothing to show (the widget's empty state).
    /// Today's steps from Apple Health; nil while Health is off or has nothing.
    public var steps: Int?
    /// The last night's sleep, minutes, and when it ended (shown only that day).
    public var lastNightMinutes: Int?
    public var lastNightEndedAt: Date?
    /// The user's sleep goal, hours.
    public var sleepGoalHours: Double?
    /// The latest weigh-in, kilograms, and when.
    public var weightKg: Double?
    public var weightRecordedAt: Date?
    /// Weigh-ins from the last 30 days, oldest first (the weight-trend widget).
    public var weightTrend: [WidgetWeightPoint]?
    /// The next planned workouts this week, soonest first.
    public var nextWorkouts: [WidgetEvent]?
    /// Today's workouts: finished sessions, and workouts planned in the calendar.
    public var todayWorkoutsDone: Int?
    public var todayWorkoutsPlanned: Int?
    /// Fasting (Pro F5): nil while fasting is off for this user. `active` nil = no fast running.
    public var fasting: WidgetFasting?
    /// Apple Health is connected (so an empty steps / energy / heart widget says "no
    /// data yet" rather than "connect Health"); today's active energy and the latest
    /// heart rate.
    public var healthConnected: Bool?
    public var activeEnergyKcal: Double?
    public var heartRate: Double?
    /// Today's plan: occurrences done, and all of today's (done + still planned).
    public var todayEventsDone: Int?
    public var todayEventsTotal: Int?
    /// The top insight in the app's words (the app's language); nil = none yet.
    public var insight: String?
    /// Favourite meals (§25): favourite templates first, then the most logged; nil while
    /// meals are hidden.
    public var favoriteMeals: [WidgetFavoriteMeal]?

    public init(
        todayKcal: Double = 0,
        kcalGoal: Double = 0,
        todayProtein: Double = 0,
        proteinGoal: Double = 0,
        todayCarbs: Double = 0,
        todayFat: Double = 0,
        workoutStreak: Int = 0,
        lastWorkoutDate: Date? = nil,
        nextEvents: [WidgetEvent] = [],
        weekAdherence: [WidgetDayStatus] = [],
        updatedAt: Date = .now,
        waterGlasses: Int? = nil,
        waterGoal: Int? = nil,
        hiddenAreas: [String]? = nil,
        steps: Int? = nil,
        lastNightMinutes: Int? = nil,
        lastNightEndedAt: Date? = nil,
        sleepGoalHours: Double? = nil,
        weightKg: Double? = nil,
        weightRecordedAt: Date? = nil,
        weightTrend: [WidgetWeightPoint]? = nil,
        nextWorkouts: [WidgetEvent]? = nil,
        todayWorkoutsDone: Int? = nil,
        todayWorkoutsPlanned: Int? = nil,
        fasting: WidgetFasting? = nil,
        healthConnected: Bool? = nil,
        activeEnergyKcal: Double? = nil,
        heartRate: Double? = nil,
        todayEventsDone: Int? = nil,
        todayEventsTotal: Int? = nil,
        insight: String? = nil,
        favoriteMeals: [WidgetFavoriteMeal]? = nil
    ) {
        self.todayKcal = todayKcal
        self.kcalGoal = kcalGoal
        self.todayProtein = todayProtein
        self.proteinGoal = proteinGoal
        self.todayCarbs = todayCarbs
        self.todayFat = todayFat
        self.workoutStreak = workoutStreak
        self.lastWorkoutDate = lastWorkoutDate
        self.nextEvents = nextEvents
        self.weekAdherence = weekAdherence
        self.updatedAt = updatedAt
        self.waterGlasses = waterGlasses
        self.waterGoal = waterGoal
        self.hiddenAreas = hiddenAreas
        self.steps = steps
        self.lastNightMinutes = lastNightMinutes
        self.lastNightEndedAt = lastNightEndedAt
        self.sleepGoalHours = sleepGoalHours
        self.weightKg = weightKg
        self.weightRecordedAt = weightRecordedAt
        self.weightTrend = weightTrend
        self.nextWorkouts = nextWorkouts
        self.todayWorkoutsDone = todayWorkoutsDone
        self.todayWorkoutsPlanned = todayWorkoutsPlanned
        self.fasting = fasting
        self.healthConnected = healthConnected
        self.activeEnergyKcal = activeEnergyKcal
        self.heartRate = heartRate
        self.todayEventsDone = todayEventsDone
        self.todayEventsTotal = todayEventsTotal
        self.insight = insight
        self.favoriteMeals = favoriteMeals
    }

    /// Whether the widgets show `area`'s lines (L14).
    public func shows(_ area: AppArea) -> Bool { !(hiddenAreas ?? []).contains(area.rawValue) }

    /// Shown only while water tracking is on.
    public var showsWater: Bool { waterGlasses != nil && (waterGoal ?? 0) > 0 }

    public var waterProgress: Double {
        guard let g = waterGlasses, let goal = waterGoal, goal > 0 else { return 0 }
        return min(Double(g) / Double(goal), 1.0)
    }

    public var kcalProgress: Double {
        guard kcalGoal > 0 else { return 0 }
        return min(todayKcal / kcalGoal, 1.0)
    }

    public var proteinProgress: Double {
        guard proteinGoal > 0 else { return 0 }
        return min(todayProtein / proteinGoal, 1.0)
    }

    // MARK: - Freshness (WID-4)

    /// True when the snapshot was written today, so "today's" numbers are today's.
    public func isFromToday(now: Date = .now, calendar: Calendar = .wellnessGregorian) -> Bool {
        LocalDate(updatedAt, calendar: calendar) == LocalDate(now, calendar: calendar)
    }

    /// The snapshot as the widgets should show it at `now`: after midnight
    /// yesterday's intake reads as zero (goals stay), past events drop out, a
    /// week from an earlier week is not shown, and a streak that has gone a
    /// full day without a workout reads as 0.
    public func resolved(at now: Date = .now, calendar: Calendar = .wellnessGregorian) -> WidgetSnapshot {
        var copy = self
        if !isFromToday(now: now, calendar: calendar) {
            copy.todayKcal = 0
            copy.todayProtein = 0
            copy.todayCarbs = 0
            copy.todayFat = 0
            if copy.waterGlasses != nil { copy.waterGlasses = 0 }
            if copy.steps != nil { copy.steps = 0 }
            if copy.todayWorkoutsDone != nil { copy.todayWorkoutsDone = 0 }
            if copy.activeEnergyKcal != nil { copy.activeEnergyKcal = 0 }
            // Today's plan is unknown until the app writes a new snapshot.
            copy.todayWorkoutsPlanned = nil
            copy.todayEventsDone = nil
            copy.todayEventsTotal = nil
        }
        // "Last night" is the night that ended today.
        if let ended = lastNightEndedAt, LocalDate(ended, calendar: calendar) != LocalDate(now, calendar: calendar) {
            copy.lastNightMinutes = nil
            copy.lastNightEndedAt = nil
        }
        copy.nextWorkouts = nextWorkouts.map { list in
            list.filter { $0.scheduledAt >= now }.sorted { $0.scheduledAt < $1.scheduledAt }
        }
        copy.nextEvents = nextEvents.filter { $0.scheduledAt >= now }.sorted { $0.scheduledAt < $1.scheduledAt }
        let thisWeek = WidgetSnapshotBuilder.weekStart(of: LocalDate(now, calendar: calendar), calendar: calendar)
        let savedWeek = WidgetSnapshotBuilder.weekStart(of: LocalDate(updatedAt, calendar: calendar), calendar: calendar)
        if thisWeek != savedWeek { copy.weekAdherence = [] }
        if workoutStreak > 0 {
            let today = LocalDate(now, calendar: calendar)
            let yesterday = today.adding(days: -1, calendar: calendar)
            let alive = lastWorkoutDate.map { LocalDate($0, calendar: calendar) >= yesterday } ?? false
            if !alive { copy.workoutStreak = 0 }
        }
        return copy
    }
}

/// A meal template the favourite-meals widget logs in one tap (§25): its numbers are
/// what the template comes to now, so the widget can add them at once.
public struct WidgetFavoriteMeal: Codable, Hashable, Sendable, Identifiable {
    /// The `MealTemplate` id.
    public var id: String
    public var name: String
    public var kcal: Double
    public var protein: Double
    public var carbs: Double
    public var fat: Double

    public init(id: String, name: String, kcal: Double, protein: Double = 0, carbs: Double = 0, fat: Double = 0) {
        self.id = id; self.name = name; self.kcal = kcal
        self.protein = protein; self.carbs = carbs; self.fat = fat
    }
}

public struct WidgetEvent: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var type: String
    public var scheduledAt: Date

    public init(id: String, title: String, type: String, scheduledAt: Date) {
        self.id = id
        self.title = title
        self.type = type
        self.scheduledAt = scheduledAt
    }
}

public struct WidgetWeightPoint: Codable, Sendable, Equatable {
    public var date: Date
    public var kg: Double

    public init(date: Date, kg: Double) {
        self.date = date
        self.kg = kg
    }
}

/// Fasting as the widgets show it.
public struct WidgetFasting: Codable, Sendable, Equatable {
    /// The running fast; nil when none is running.
    public var active: Active?
    /// The planned length of the next fast (the user's last preset), minutes.
    public var nextTargetMinutes: Int

    public struct Active: Codable, Sendable, Equatable {
        public var startedAt: Date
        public var targetMinutes: Int

        public init(startedAt: Date, targetMinutes: Int) {
            self.startedAt = startedAt
            self.targetMinutes = targetMinutes
        }

        public var targetEnd: Date { startedAt.addingTimeInterval(TimeInterval(targetMinutes * 60)) }

        public func progress(at now: Date) -> Double {
            guard targetMinutes > 0 else { return 0 }
            return min(max(now.timeIntervalSince(startedAt) / Double(targetMinutes * 60), 0), 1)
        }
    }

    public init(active: Active? = nil, nextTargetMinutes: Int) {
        self.active = active
        self.nextTargetMinutes = nextTargetMinutes
    }
}

public struct WidgetDayStatus: Codable, Sendable, Equatable {
    public var dayOfWeek: Int
    public var mealsLogged: Bool
    public var workoutDone: Bool
    public var sleepLogged: Bool

    public init(dayOfWeek: Int, mealsLogged: Bool = false, workoutDone: Bool = false, sleepLogged: Bool = false) {
        self.dayOfWeek = dayOfWeek
        self.mealsLogged = mealsLogged
        self.workoutDone = workoutDone
        self.sleepLogged = sleepLogged
    }

    public var score: Int {
        (mealsLogged ? 1 : 0) + (workoutDone ? 1 : 0) + (sleepLogged ? 1 : 0)
    }
}

public enum WidgetSnapshotStore: Sendable {
    /// The app group the app and the widget extension share.
    public static let suiteName = "group.com.matan.wellnessx123"
    private static let key = "widget_snapshot"

    /// The app-group defaults the widgets share with the app. Every function takes
    /// `defaults` so tests can point it at an isolated suite; nil (the default for
    /// callers that pass nothing) is the app group.
    static func shared(_ defaults: UserDefaults?) -> UserDefaults? {
        defaults ?? UserDefaults(suiteName: suiteName)
    }

    public static func save(_ snapshot: WidgetSnapshot, defaults: UserDefaults? = nil) {
        guard let defaults = shared(defaults) else { return }
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: key)
    }

    /// The saved snapshot as the widgets should show it at `date` (yesterday's
    /// intake zeroed, past events dropped, an old week hidden, WID-4), with any
    /// widget-button taps the app has not picked up yet laid on top (§25 H6).
    public static func loadResolved(at date: Date = .now, defaults: UserDefaults? = nil) -> WidgetSnapshot? {
        guard let resolved = load(defaults: defaults)?.resolved(at: date) else { return nil }
        return WidgetActionQueue(defaults: defaults).apply(to: resolved, at: date)
    }

    /// The snapshot resolved for each of `dates` (a widget timeline), read and decoded
    /// once — the extension has a tight memory budget, and a timeline asks for several.
    public static func loadResolved(at dates: [Date], defaults: UserDefaults? = nil) -> [WidgetSnapshot?] {
        let saved = load(defaults: defaults)
        let pending = WidgetActionQueue(defaults: defaults).pending()
        return dates.map { date in
            saved.map { WidgetActionQueue.apply(pending, to: $0.resolved(at: date), at: date) }
        }
    }

    /// The moments a widget timeline needs its own entry: now, and the next
    /// midnight, when "today's" numbers must roll to zero without the app running.
    public static func timelineDates(from now: Date = .now, calendar: Calendar = .wellnessGregorian) -> [Date] {
        let tomorrow = LocalDate(now, calendar: calendar).adding(days: 1, calendar: calendar).startOfDay(calendar: calendar)
        return [now, tomorrow]
    }

    /// Forgets the snapshot (after a data reset), so widgets show their empty state.
    public static func clear(defaults: UserDefaults? = nil) {
        shared(defaults)?.removeObject(forKey: key)
    }

    public static func load(defaults: UserDefaults? = nil) -> WidgetSnapshot? {
        guard let defaults = shared(defaults) else { return nil }
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }
}

// MARK: - Decoding older / damaged snapshots

extension WidgetSnapshot {
    /// Every field read on its own: a field missing (a snapshot written by an older app,
    /// read by the updated extension before the app runs) or unreadable takes its
    /// default instead of losing the whole snapshot. A missing `updatedAt` reads as long
    /// ago, so the widgets mark the numbers stale.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        todayKcal = (try? c.decodeIfPresent(Double.self, forKey: .todayKcal)) ?? 0
        kcalGoal = (try? c.decodeIfPresent(Double.self, forKey: .kcalGoal)) ?? 0
        todayProtein = (try? c.decodeIfPresent(Double.self, forKey: .todayProtein)) ?? 0
        proteinGoal = (try? c.decodeIfPresent(Double.self, forKey: .proteinGoal)) ?? 0
        todayCarbs = (try? c.decodeIfPresent(Double.self, forKey: .todayCarbs)) ?? 0
        todayFat = (try? c.decodeIfPresent(Double.self, forKey: .todayFat)) ?? 0
        workoutStreak = (try? c.decodeIfPresent(Int.self, forKey: .workoutStreak)) ?? 0
        lastWorkoutDate = (try? c.decodeIfPresent(Date.self, forKey: .lastWorkoutDate)) ?? nil
        nextEvents = (try? c.decodeIfPresent([WidgetEvent].self, forKey: .nextEvents)) ?? []
        weekAdherence = (try? c.decodeIfPresent([WidgetDayStatus].self, forKey: .weekAdherence)) ?? []
        updatedAt = (try? c.decodeIfPresent(Date.self, forKey: .updatedAt)) ?? .distantPast
        waterGlasses = (try? c.decodeIfPresent(Int.self, forKey: .waterGlasses)) ?? nil
        waterGoal = (try? c.decodeIfPresent(Int.self, forKey: .waterGoal)) ?? nil
        hiddenAreas = (try? c.decodeIfPresent([String].self, forKey: .hiddenAreas)) ?? nil
        steps = (try? c.decodeIfPresent(Int.self, forKey: .steps)) ?? nil
        lastNightMinutes = (try? c.decodeIfPresent(Int.self, forKey: .lastNightMinutes)) ?? nil
        lastNightEndedAt = (try? c.decodeIfPresent(Date.self, forKey: .lastNightEndedAt)) ?? nil
        sleepGoalHours = (try? c.decodeIfPresent(Double.self, forKey: .sleepGoalHours)) ?? nil
        weightKg = (try? c.decodeIfPresent(Double.self, forKey: .weightKg)) ?? nil
        weightRecordedAt = (try? c.decodeIfPresent(Date.self, forKey: .weightRecordedAt)) ?? nil
        weightTrend = (try? c.decodeIfPresent([WidgetWeightPoint].self, forKey: .weightTrend)) ?? nil
        nextWorkouts = (try? c.decodeIfPresent([WidgetEvent].self, forKey: .nextWorkouts)) ?? nil
        todayWorkoutsDone = (try? c.decodeIfPresent(Int.self, forKey: .todayWorkoutsDone)) ?? nil
        todayWorkoutsPlanned = (try? c.decodeIfPresent(Int.self, forKey: .todayWorkoutsPlanned)) ?? nil
        fasting = (try? c.decodeIfPresent(WidgetFasting.self, forKey: .fasting)) ?? nil
        healthConnected = (try? c.decodeIfPresent(Bool.self, forKey: .healthConnected)) ?? nil
        activeEnergyKcal = (try? c.decodeIfPresent(Double.self, forKey: .activeEnergyKcal)) ?? nil
        heartRate = (try? c.decodeIfPresent(Double.self, forKey: .heartRate)) ?? nil
        todayEventsDone = (try? c.decodeIfPresent(Int.self, forKey: .todayEventsDone)) ?? nil
        todayEventsTotal = (try? c.decodeIfPresent(Int.self, forKey: .todayEventsTotal)) ?? nil
        insight = (try? c.decodeIfPresent(String.self, forKey: .insight)) ?? nil
        favoriteMeals = (try? c.decodeIfPresent([WidgetFavoriteMeal].self, forKey: .favoriteMeals)) ?? nil
    }
}

extension WidgetFavoriteMeal {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        kcal = (try? c.decodeIfPresent(Double.self, forKey: .kcal)) ?? 0
        protein = (try? c.decodeIfPresent(Double.self, forKey: .protein)) ?? 0
        carbs = (try? c.decodeIfPresent(Double.self, forKey: .carbs)) ?? 0
        fat = (try? c.decodeIfPresent(Double.self, forKey: .fat)) ?? 0
    }
}
