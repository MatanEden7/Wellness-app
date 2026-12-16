import Foundation
import WellnessDomain
import WellnessModels

// What each Home widget shows (F6, `docs/FEATURE_BRIEFS.md` §25): one metric per
// widget, computed here from plain numbers so it is unit-tested and shared by the
// app's Home and the iOS widgets. The app fills `HomeWidgetInputs` from its stores;
// the widget extension fills it from the `WidgetSnapshot` (`init(snapshot:)`). The
// views that draw a reading live in `WellnessWidgetsUI`.

/// The unit a widget's value is in. The views localize it.
public enum HomeWidgetUnit: String, Sendable, Hashable {
    case kcal, grams, glasses, hours, kg, steps, bpm, sessions, days, events
    /// Minutes, drawn as h:mm (the fast timer).
    case duration
    case none

    /// Digits after the decimal point.
    public var decimals: Int {
        switch self {
        case .hours, .kg: 1
        default: 0
        }
    }
}

/// The tint family a widget belongs to (icon and accent colour).
public enum HomeWidgetCategory: String, Sendable, Hashable, CaseIterable {
    case calories, protein, carbs, fat, water, workouts, sleep, weight, activity, heart, fasting, schedule,
         insights, general
}

/// The line under a widget's value: what the number means.
public enum HomeWidgetCaption: String, Sendable, Hashable {
    case today, thisWeek, remainingToday, remainingThisWeek, lastNight, weekAverage, latest, inARow,
         doneToday, elapsed, nextUp, change30Days
}

/// Why a widget has no value to show. Each has a clean message, never an empty box.
public enum HomeWidgetEmpty: String, Sendable, Hashable, CaseIterable {
    /// Nutrition before the profile is set up.
    case noProfile
    /// Nothing recorded yet.
    case noData
    /// Apple Health isn't connected.
    case connectHealth
    /// No workout / event planned.
    case nothingPlanned
    /// No fast running.
    case notFasting
    /// Fewer than two weigh-ins.
    case noWeighIns
    /// Nothing eaten all week (a first day): a prompt, not "0 of 2,670".
    case nothingEaten
    /// No workout all week: a prompt, not "0".
    case noWorkouts
    /// No streak yet: a prompt, not "0 days in a row".
    case noStreak
}

/// The per-widget settings (Pro, `ProFeatures.customHome`). Stored with the widget;
/// ignored (defaults) while Pro is off.
public struct HomeWidgetOptions: Codable, Hashable, Sendable {
    /// Goal widgets: show what is left to the goal instead of what was eaten / drunk.
    public var showsRemaining: Bool
    /// Hide the small trend line.
    public var hidesTrend: Bool

    public static let standard = HomeWidgetOptions()

    public init(showsRemaining: Bool = false, hidesTrend: Bool = false) {
        self.showsRemaining = showsRemaining
        self.hidesTrend = hidesTrend
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        showsRemaining = (try? c.decode(Bool.self, forKey: .showsRemaining)) ?? false
        hidesTrend = (try? c.decode(Bool.self, forKey: .hidesTrend)) ?? false
    }
}

/// Everything the widgets read, as plain numbers. Missing data stays nil (or empty)
/// so each widget can say so cleanly.
public struct HomeWidgetInputs: Equatable, Sendable {
    public var now: Date
    /// The Day/Week switch on Home: intake and sessions are the week's.
    public var isWeek: Bool

    // Nutrition (in the shown range).
    public var hasProfile: Bool
    public var kcal: Double
    public var protein: Double
    public var carbs: Double
    public var fat: Double
    public var kcalGoal: Double
    public var proteinGoal: Double
    public var carbsGoal: Double
    public var fatGoal: Double
    /// The last seven days, oldest first (the small trend line).
    public var dailyKcal: [Double]
    public var dailyProtein: [Double]
    public var dailyCarbs: [Double]
    public var dailyFat: [Double]

    // Water (nil = tracking off).
    public var waterGlasses: Int?
    public var waterGoal: Int
    public var dailyWater: [Double]

    // Schedule.
    public var nextWorkout: WidgetEvent?
    public var todayDone: Int
    public var todayPlanned: Int

    // Fasting.
    public var fastStartedAt: Date?
    public var fastTargetMinutes: Int?

    // Workouts.
    public var sessions: Int
    public var dailySessions: [Double]
    public var streak: Int

    // Sleep.
    /// Last night's hours (day) or the week's average (week); nil = nothing logged.
    public var sleepHours: Double?
    public var dailySleep: [Double]
    public var sleepGoalHours: Double
    public var lastNightStart: Date?
    public var lastNightEnd: Date?

    // Body weight.
    public var weightKg: Double?
    /// The last 30 days of weigh-ins, oldest first.
    public var weightSeries: [Double]

    // Apple Health.
    public var healthConnected: Bool
    public var steps: Int?
    public var activeKcal: Double?
    public var heartRate: Double?

    /// The top insight, already worded; nil = none yet.
    public var insight: String?

    public init(
        now: Date = .now, isWeek: Bool = false, hasProfile: Bool = false,
        kcal: Double = 0, protein: Double = 0, carbs: Double = 0, fat: Double = 0,
        kcalGoal: Double = 0, proteinGoal: Double = 0, carbsGoal: Double = 0, fatGoal: Double = 0,
        dailyKcal: [Double] = [], dailyProtein: [Double] = [], dailyCarbs: [Double] = [], dailyFat: [Double] = [],
        waterGlasses: Int? = nil, waterGoal: Int = 0, dailyWater: [Double] = [],
        nextWorkout: WidgetEvent? = nil, todayDone: Int = 0, todayPlanned: Int = 0,
        fastStartedAt: Date? = nil, fastTargetMinutes: Int? = nil,
        sessions: Int = 0, dailySessions: [Double] = [], streak: Int = 0,
        sleepHours: Double? = nil, dailySleep: [Double] = [], sleepGoalHours: Double = 8,
        lastNightStart: Date? = nil, lastNightEnd: Date? = nil,
        weightKg: Double? = nil, weightSeries: [Double] = [],
        healthConnected: Bool = false, steps: Int? = nil, activeKcal: Double? = nil, heartRate: Double? = nil,
        insight: String? = nil
    ) {
        self.now = now; self.isWeek = isWeek; self.hasProfile = hasProfile
        self.kcal = kcal; self.protein = protein; self.carbs = carbs; self.fat = fat
        self.kcalGoal = kcalGoal; self.proteinGoal = proteinGoal; self.carbsGoal = carbsGoal; self.fatGoal = fatGoal
        self.dailyKcal = dailyKcal; self.dailyProtein = dailyProtein; self.dailyCarbs = dailyCarbs; self.dailyFat = dailyFat
        self.waterGlasses = waterGlasses; self.waterGoal = waterGoal; self.dailyWater = dailyWater
        self.nextWorkout = nextWorkout; self.todayDone = todayDone; self.todayPlanned = todayPlanned
        self.fastStartedAt = fastStartedAt; self.fastTargetMinutes = fastTargetMinutes
        self.sessions = sessions; self.dailySessions = dailySessions; self.streak = streak
        self.sleepHours = sleepHours; self.dailySleep = dailySleep; self.sleepGoalHours = sleepGoalHours
        self.lastNightStart = lastNightStart; self.lastNightEnd = lastNightEnd
        self.weightKg = weightKg; self.weightSeries = weightSeries
        self.healthConnected = healthConnected; self.steps = steps; self.activeKcal = activeKcal; self.heartRate = heartRate
        self.insight = insight
    }

    /// The inputs the iOS widgets have: the app's shared snapshot (resolve it for `now`
    /// first). What a snapshot doesn't carry (one saved by an older app) stays empty, and
    /// those widgets say so.
    public init(snapshot s: WidgetSnapshot, now: Date = .now, calendar: Calendar = .wellnessGregorian) {
        let today = LocalDate(now, calendar: calendar)
        let nightEnd = s.lastNightEndedAt
        var nightStart: Date?
        if let end = nightEnd, let minutes = s.lastNightMinutes { nightStart = end.addingTimeInterval(-Double(minutes) * 60) }
        let done = s.todayEventsDone ?? 0
        let planned = s.todayEventsTotal.map { max($0 - done, 0) }
            ?? s.nextEvents.filter { LocalDate($0.scheduledAt, calendar: calendar) == today }.count
        self.init(
            now: now, hasProfile: s.kcalGoal > 0,
            kcal: s.todayKcal, protein: s.todayProtein, carbs: s.todayCarbs, fat: s.todayFat,
            kcalGoal: s.kcalGoal, proteinGoal: s.proteinGoal,
            waterGlasses: s.showsWater ? s.waterGlasses : nil, waterGoal: s.waterGoal ?? 0,
            nextWorkout: s.nextWorkouts?.first { $0.scheduledAt >= now }
                ?? s.nextEvents.first { $0.type == "workout" },
            todayDone: done, todayPlanned: planned,
            fastStartedAt: s.fasting?.active?.startedAt, fastTargetMinutes: s.fasting?.active?.targetMinutes,
            sessions: s.todayWorkoutsDone ?? s.weekAdherence.filter(\.workoutDone).count,
            streak: s.workoutStreak,
            sleepHours: s.lastNightMinutes.map { Double($0) / 60 },
            sleepGoalHours: s.sleepGoalHours ?? 8,
            lastNightStart: nightStart, lastNightEnd: nightEnd,
            weightKg: s.weightKg, weightSeries: s.weightTrend?.map(\.kg) ?? [],
            healthConnected: s.healthConnected ?? (s.steps != nil),
            steps: s.steps, activeKcal: s.activeEnergyKcal, heartRate: s.heartRate,
            insight: s.insight)
    }
}

/// One widget's result: the value, its goal and progress, the unit, a tiny trend,
/// and what the value means, or why there is none.
public struct HomeWidgetReading: Equatable, Sendable {
    public var value: Double?
    public var goal: Double?
    public var unit: HomeWidgetUnit
    public var caption: HomeWidgetCaption?
    /// Oldest first; fewer than two points = no trend line.
    public var trend: [Double]
    /// Free text the widget shows: the next workout's name, the insight.
    public var text: String?
    /// A time the widget shows: the next workout, the fast's start, bedtime.
    public var date: Date?
    /// Wake-up time (last night).
    public var endDate: Date?
    /// The change over the trend (weight trend), signed.
    public var change: Double?
    /// Set when there is nothing to show; the widget draws this message instead.
    public var empty: HomeWidgetEmpty?

    public init(
        value: Double? = nil, goal: Double? = nil, unit: HomeWidgetUnit = .none, caption: HomeWidgetCaption? = nil,
        trend: [Double] = [], text: String? = nil, date: Date? = nil, endDate: Date? = nil,
        change: Double? = nil, empty: HomeWidgetEmpty? = nil
    ) {
        self.value = value; self.goal = goal; self.unit = unit; self.caption = caption
        self.trend = trend; self.text = text; self.date = date; self.endDate = endDate
        self.change = change; self.empty = empty
    }

    public static func empty(_ reason: HomeWidgetEmpty, unit: HomeWidgetUnit = .none) -> HomeWidgetReading {
        HomeWidgetReading(unit: unit, empty: reason)
    }

    /// 0…1 toward the goal; nil without one.
    public var progress: Double? {
        guard let value, let goal, goal > 0 else { return nil }
        return min(max(value / goal, 0), 1)
    }

    public var hasTrend: Bool { trend.count >= 2 && trend.contains { $0 != 0 } }

    /// The reading for `kind`. Combined cards (parked) have none: the app draws them
    /// with their old views.
    public static func make(
        _ kind: HomeCardKind, _ input: HomeWidgetInputs, options: HomeWidgetOptions = .standard
    ) -> HomeWidgetReading {
        var reading = base(kind, input)
        if options.showsRemaining, kind.supportsRemaining, reading.empty == nil,
           let value = reading.value, let goal = reading.goal, goal > 0 {
            reading.value = max(goal - value, 0)
            reading.caption = input.isWeek && kind != .water ? .remainingThisWeek : .remainingToday
        }
        if options.hidesTrend { reading.trend = [] }
        return reading
    }

    private static func base(_ kind: HomeCardKind, _ i: HomeWidgetInputs) -> HomeWidgetReading {
        let range: HomeWidgetCaption = i.isWeek ? .thisWeek : .today
        func intake(_ value: Double, _ goal: Double, _ trend: [Double], _ unit: HomeWidgetUnit) -> HomeWidgetReading {
            guard i.hasProfile else { return .empty(.noProfile, unit: unit) }
            // Nothing eaten all week: say what to do. A day that hasn't started yet in a
            // week with meals still shows "0 of the goal", which is true and expected.
            guard i.kcal > 0 || i.dailyKcal.contains(where: { $0 > 0 }) else { return .empty(.nothingEaten, unit: unit) }
            return HomeWidgetReading(value: value.rounded(), goal: goal > 0 ? goal.rounded() : nil, unit: unit,
                                     caption: range, trend: trend)
        }
        switch kind {
        case .calories: return intake(i.kcal, i.kcalGoal, i.dailyKcal, .kcal)
        case .protein: return intake(i.protein, i.proteinGoal, i.dailyProtein, .grams)
        case .carbs: return intake(i.carbs, i.carbsGoal, i.dailyCarbs, .grams)
        case .fat: return intake(i.fat, i.fatGoal, i.dailyFat, .grams)
        case .water:
            guard let glasses = i.waterGlasses else { return .empty(.noData, unit: .glasses) }
            return HomeWidgetReading(value: Double(glasses), goal: i.waterGoal > 0 ? Double(i.waterGoal) : nil,
                                     unit: .glasses, caption: .today, trend: i.dailyWater)
        case .todaySchedule:
            let total = i.todayDone + i.todayPlanned
            guard total > 0 else { return .empty(.nothingPlanned, unit: .events) }
            return HomeWidgetReading(value: Double(i.todayDone), goal: Double(total), unit: .events, caption: .doneToday)
        case .nextWorkout:
            guard let next = i.nextWorkout else { return .empty(.nothingPlanned) }
            return HomeWidgetReading(caption: .nextUp, text: next.title, date: next.scheduledAt)
        case .fasting:
            guard let start = i.fastStartedAt else { return .empty(.notFasting, unit: .duration) }
            let minutes = max(i.now.timeIntervalSince(start) / 60, 0).rounded(.down)
            return HomeWidgetReading(value: minutes, goal: i.fastTargetMinutes.map(Double.init), unit: .duration,
                                     caption: .elapsed, date: start)
        case .workoutsStat:
            guard i.sessions > 0 || i.dailySessions.contains(where: { $0 > 0 }) else {
                return .empty(.noWorkouts, unit: .sessions)
            }
            return HomeWidgetReading(value: Double(i.sessions), unit: .sessions, caption: range,
                                     trend: i.dailySessions)
        case .streak:
            guard i.streak > 0 else { return .empty(.noStreak, unit: .days) }
            return HomeWidgetReading(value: Double(i.streak), unit: .days, caption: .inARow)
        case .sleepStat:
            guard let hours = i.sleepHours else { return .empty(.noData, unit: .hours) }
            return HomeWidgetReading(value: rounded1(hours), goal: i.isWeek ? nil : i.sleepGoalHours,
                                     unit: .hours, caption: i.isWeek ? .weekAverage : .lastNight, trend: i.dailySleep)
        case .lastNightSleep:
            guard let start = i.lastNightStart, let end = i.lastNightEnd, end > start else {
                return .empty(.noData, unit: .hours)
            }
            return HomeWidgetReading(value: rounded1(end.timeIntervalSince(start) / 3600), goal: i.sleepGoalHours,
                                     unit: .hours, caption: .lastNight, date: start, endDate: end)
        case .weightStat:
            guard let kg = i.weightKg else { return .empty(.noData, unit: .kg) }
            return HomeWidgetReading(value: rounded1(kg), unit: .kg, caption: .latest, trend: i.weightSeries)
        case .weightTrend:
            guard i.weightSeries.count >= 2, let first = i.weightSeries.first, let last = i.weightSeries.last else {
                return .empty(.noWeighIns, unit: .kg)
            }
            return HomeWidgetReading(value: rounded1(last), unit: .kg, caption: .change30Days,
                                     trend: i.weightSeries, change: rounded1(last - first))
        case .steps:
            guard i.healthConnected else { return .empty(.connectHealth, unit: .steps) }
            guard let steps = i.steps else { return .empty(.noData, unit: .steps) }
            return HomeWidgetReading(value: Double(steps), unit: .steps, caption: .today)
        case .activeEnergy:
            guard i.healthConnected else { return .empty(.connectHealth, unit: .kcal) }
            guard let kcal = i.activeKcal else { return .empty(.noData, unit: .kcal) }
            return HomeWidgetReading(value: kcal.rounded(), unit: .kcal, caption: .today)
        case .heartRate:
            guard i.healthConnected else { return .empty(.connectHealth, unit: .bpm) }
            guard let bpm = i.heartRate else { return .empty(.noData, unit: .bpm) }
            return HomeWidgetReading(value: bpm.rounded(), unit: .bpm, caption: .latest)
        case .insights:
            guard let text = i.insight, !text.isEmpty else { return .empty(.noData) }
            return HomeWidgetReading(text: text)
        case .quickLog:
            return HomeWidgetReading()
        case .nutrition, .schedule, .quickStats, .health, .macroRings, .waterCard, .fastingCard, .insightsCard:
            return HomeWidgetReading()
        }
    }

    private static func rounded1(_ value: Double) -> Double { (value * 10).rounded() / 10 }

    /// Where tapping an empty `kind` widget goes: the one action its message names.
    /// nil when the widget's own button is the action (water, fasting) or there's none
    /// to take (insights come by themselves, Apple Health data arrives on its own).
    public static func emptyLink(_ kind: HomeCardKind, _ empty: HomeWidgetEmpty) -> WellnessDeepLink? {
        switch (kind, empty) {
        case (.calories, .nothingEaten), (.protein, .nothingEaten), (.carbs, .nothingEaten), (.fat, .nothingEaten):
            .newMeal
        case (.workoutsStat, .noWorkouts), (.streak, .noStreak): .workouts
        case (.nextWorkout, .nothingPlanned), (.todaySchedule, .nothingPlanned): .calendar
        case (.sleepStat, .noData), (.lastNightSleep, .noData): .sleep
        case (.weightStat, .noData), (.weightTrend, .noWeighIns): .weighIn
        default: nil
        }
    }
}

/// The small trend lines: one value per day for the last `days` days, oldest first,
/// today last. Pure, so the app's Home and the tests build them the same way.
public enum HomeWidgetSeries {
    public static func days(endingOn today: LocalDate, count: Int = 7, calendar: Calendar = .wellnessGregorian) -> [LocalDate] {
        (0..<max(count, 0)).reversed().map { today.adding(days: -$0, calendar: calendar) }
    }

    /// Each day's macros, summed the way Home shows them (rounded meal rows, UI-9).
    public static func dailyMacros(_ meals: [Meal], today: LocalDate, count: Int = 7,
                                   calendar: Calendar = .wellnessGregorian) -> [DisplayedMacros] {
        days(endingOn: today, count: count, calendar: calendar).map { day in
            DisplayedMacros(meals: meals.filter { $0.date == day.intValue })
        }
    }

    /// Finished sessions started on each day.
    public static func dailySessions(_ sessions: [WorkoutSession], today: LocalDate, count: Int = 7,
                                     calendar: Calendar = .wellnessGregorian) -> [Double] {
        days(endingOn: today, count: count, calendar: calendar).map { day in
            Double(sessions.filter { $0.endedAt != nil && LocalDate($0.startedAt, calendar: calendar) == day }.count)
        }
    }

    /// Hours slept in the nights that ended on each day.
    public static func dailySleep(_ entries: [SleepEntry], today: LocalDate, count: Int = 7,
                                  calendar: Calendar = .wellnessGregorian) -> [Double] {
        days(endingOn: today, count: count, calendar: calendar).map { day in
            entries.filter { $0.endedAt.map { LocalDate($0, calendar: calendar) == day } ?? false }
                .compactMap(\.durationInHours).reduce(0, +)
        }
    }

    /// The latest finished night that ended in the last 36 hours.
    public static func lastNight(_ entries: [SleepEntry], now: Date) -> SleepEntry? {
        entries.filter { ($0.endedAt ?? .distantPast) >= now.addingTimeInterval(-36 * 3600) && ($0.endedAt ?? .distantFuture) <= now }
            .max { ($0.endedAt ?? .distantPast) < ($1.endedAt ?? .distantPast) }
    }
}

/// The calories & macros card as one widget (the iOS Home Screen's "תזונה", medium
/// and large): calories with its goal, and protein / carbs / fat with theirs — the
/// same readings the single widgets show.
public struct HomeNutritionReading: Equatable, Sendable {
    public var calories: HomeWidgetReading
    public var protein: HomeWidgetReading
    public var carbs: HomeWidgetReading
    public var fat: HomeWidgetReading

    /// Why there is nothing to show (no profile yet), or nil.
    public var empty: HomeWidgetEmpty? { calories.empty }

    public var macros: [(kind: HomeCardKind, reading: HomeWidgetReading)] {
        [(.protein, protein), (.carbs, carbs), (.fat, fat)]
    }

    public static func make(_ input: HomeWidgetInputs, options: HomeWidgetOptions = .standard) -> HomeNutritionReading {
        HomeNutritionReading(
            calories: .make(.calories, input, options: options),
            protein: .make(.protein, input, options: options),
            carbs: .make(.carbs, input, options: options),
            fat: .make(.fat, input, options: options))
    }

    public static func == (a: Self, b: Self) -> Bool {
        a.calories == b.calories && a.protein == b.protein && a.carbs == b.carbs && a.fat == b.fat
    }
}

public extension HomeCardKind {
    /// What VoiceOver reads for a widget's value — the phrase the iOS Home Screen, Lock
    /// Screen and Watch widgets use ("1,200 מתוך 2,670 קלוריות", the next workout and
    /// its time, a fast's start and goal), so a widget reads the same in the app and on
    /// the iPhone. nil = nothing a phrase can say (empty, text only, a card).
    func spokenValue(_ reading: HomeWidgetReading, locale: Locale, timeZone: TimeZone) -> String? {
        HomeScreenWidgetKind.allCases.first { $0.homeCard == self }?
            .spokenLabel(reading, locale: locale, timeZone: timeZone)
    }
}
