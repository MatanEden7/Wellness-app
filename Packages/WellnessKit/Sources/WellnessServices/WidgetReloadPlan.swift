import Foundation

/// Which widgets to reload after the app writes a new snapshot, and when a widget's
/// timeline should ask again on its own. WidgetKit gives each widget a daily reload
/// budget; reloading every kind on every write (logging three foods = three full
/// reloads of ~30 kinds) spends it on widgets whose numbers didn't move.
///
/// Rules:
/// - a kind reloads when a part of the snapshot it reads changed;
/// - the areas shown (`hiddenAreas`) or a first snapshot reload everything;
/// - a write that only moves `updatedAt` reloads the kinds that say "stale", and only
///   when their stale moment would move by an hour or more (`staleSlack`) — at most
///   one such reload an hour;
/// - nothing changed: no reload.
public enum WidgetReloadPlan {
    /// A group of snapshot fields that widgets read together.
    public enum Part: String, CaseIterable, Sendable {
        case nutrition, water, schedule, streak, sleep, weight, health, fasting, insight, favorites
    }

    /// Every stored field of `WidgetSnapshot`, by part. `updatedAt` and `hiddenAreas` are
    /// handled on their own. A test keeps this in step with the struct's fields.
    public static let fields: [Part: [String]] = [
        .nutrition: ["todayKcal", "kcalGoal", "todayProtein", "proteinGoal", "todayCarbs", "todayFat"],
        .water: ["waterGlasses", "waterGoal"],
        .schedule: ["nextEvents", "nextWorkouts", "todayWorkoutsDone", "todayWorkoutsPlanned",
                    "todayEventsDone", "todayEventsTotal"],
        .streak: ["workoutStreak", "lastWorkoutDate", "weekAdherence"],
        .sleep: ["lastNightMinutes", "lastNightEndedAt", "sleepGoalHours"],
        .weight: ["weightKg", "weightRecordedAt", "weightTrend"],
        .health: ["steps", "healthConnected", "activeEnergyKcal", "heartRate"],
        .fasting: ["fasting"],
        .insight: ["insight"],
        .favorites: ["favoriteMeals"],
    ]
    public static let globalFields = ["updatedAt", "hiddenAreas"]

    /// The parts each widget kind reads. Every kind in `WidgetGallery.allKinds` is here.
    public static let parts: [String: Set<Part>] = {
        var map: [String: Set<Part>] = [
            "TodayWidget": [.nutrition, .water, .schedule],
            "TodayCustomWidget": [.nutrition, .water, .schedule],
            "MyStatsWidget": Set(Part.allCases),          // the user picks any stat
            "NextUpWidget": [.schedule],
            "WeekWidget": [.streak],
            "StreakWidget": [.streak],
            "LockScreenCalorie": [.nutrition],
            "LockScreenNextEvent": [.schedule],
            "LockScreenStreak": [.streak],
            "Home.favoriteMeals": [.favorites],
            "Home.todayStandBy": [.nutrition, .water, .fasting, .schedule],
        ]
        for kind in HomeScreenWidgetKind.allCases { map[kind.widgetKind] = kind.reloadParts }
        return map
    }()

    /// How far a stale moment may drift before the widgets saying "stale" reload.
    public static let staleSlack: TimeInterval = 3600

    /// Kinds that show the "open the app to update" line.
    public static let staleKinds: Set<String> = Set(
        HomeScreenWidgetKind.allCases.filter(\.showsStaleness).map(\.widgetKind)
    ).union(["Home.todayStandBy"])

    public static func changedParts(old: WidgetSnapshot, new: WidgetSnapshot) -> Set<Part> {
        var changed = Set<Part>()
        func check(_ part: Part, _ same: Bool) { if !same { changed.insert(part) } }
        check(.nutrition, old.todayKcal == new.todayKcal && old.kcalGoal == new.kcalGoal
              && old.todayProtein == new.todayProtein && old.proteinGoal == new.proteinGoal
              && old.todayCarbs == new.todayCarbs && old.todayFat == new.todayFat)
        check(.water, old.waterGlasses == new.waterGlasses && old.waterGoal == new.waterGoal)
        check(.schedule, old.nextEvents == new.nextEvents && old.nextWorkouts == new.nextWorkouts
              && old.todayWorkoutsDone == new.todayWorkoutsDone
              && old.todayWorkoutsPlanned == new.todayWorkoutsPlanned
              && old.todayEventsDone == new.todayEventsDone && old.todayEventsTotal == new.todayEventsTotal)
        check(.streak, old.workoutStreak == new.workoutStreak && old.lastWorkoutDate == new.lastWorkoutDate
              && old.weekAdherence == new.weekAdherence)
        check(.sleep, old.lastNightMinutes == new.lastNightMinutes
              && old.lastNightEndedAt == new.lastNightEndedAt && old.sleepGoalHours == new.sleepGoalHours)
        check(.weight, old.weightKg == new.weightKg && old.weightRecordedAt == new.weightRecordedAt
              && old.weightTrend == new.weightTrend)
        check(.health, old.steps == new.steps && old.healthConnected == new.healthConnected
              && old.activeEnergyKcal == new.activeEnergyKcal && old.heartRate == new.heartRate)
        check(.fasting, old.fasting == new.fasting)
        check(.insight, old.insight == new.insight)
        check(.favorites, old.favoriteMeals == new.favoriteMeals)
        return changed
    }

    /// The kinds to reload when `new` replaces `old` (nil = none saved yet).
    public static func kinds(old: WidgetSnapshot?, new: WidgetSnapshot) -> Set<String> {
        let all = Set(parts.keys)
        guard let old else { return all }
        if old.hiddenAreas ?? [] != new.hiddenAreas ?? [] { return all }
        let changed = changedParts(old: old, new: new)
        var out = Set(parts.filter { !$0.value.isDisjoint(with: changed) }.keys)
        if new.staleAt.timeIntervalSince(old.staleAt) >= staleSlack || new.staleAt < old.staleAt {
            out.formUnion(staleKinds)
        }
        return out
    }
}

// MARK: - Widget taps

extension WidgetReloadPlan {
    /// The part a queued tap changes on screen (`WidgetActionQueue.apply`): a glass the
    /// water count, "done" the next-up list, start / stop the fast, a favourite meal
    /// today's calories.
    public static func part(for kind: WidgetAction.Kind) -> Part {
        switch kind {
        case .addWater: .water
        case .markDone: .schedule
        case .startFast, .stopFast: .fasting
        case .logMeal: .nutrition
        }
    }

    /// The widget kinds to reload after a tap of `kind`.
    public static func kinds(after kind: WidgetAction.Kind) -> Set<String> {
        let part = part(for: kind)
        return Set(parts.filter { $0.value.contains(part) }.keys)
    }

    /// The Control Center controls whose value a tap changes (`Control.*` kinds); the
    /// favourite-meal and log-meal controls are plain buttons with no value.
    public static func controlKinds(after kind: WidgetAction.Kind) -> Set<String> {
        switch kind {
        case .addWater: ["Control.water"]
        case .startFast, .stopFast: ["Control.fast"]
        case .markDone, .logMeal: []
        }
    }
}

extension HomeScreenWidgetKind {
    /// The snapshot parts this Home widget reads.
    var reloadParts: Set<WidgetReloadPlan.Part> {
        switch self {
        case .calories, .protein, .carbs, .fat, .nutrition: [.nutrition]
        case .water: [.water]
        case .todaySchedule, .nextWorkout, .todayWorkouts: [.schedule]
        case .fastTimer: [.fasting]
        case .streak: [.streak]
        case .sleep, .lastNight: [.sleep]
        case .weight, .weightTrend: [.weight]
        case .steps, .activeEnergy, .heartRate: [.health]
        case .insights: [.insight]
        case .quickLog: [.water, .fasting]
        }
    }
}

// MARK: - Timeline refresh

/// When a widget's timeline asks again on its own. The app reloads on every change, so
/// a timeline only has to cover the moments the clock alone changes the widget
/// (midnight, a fast reaching its goal, a workout starting, numbers turning stale):
/// it asks again after its last entry, and at least every `backstop` in case a reload
/// was missed — about 4–6 times a day instead of every 15 minutes.
public enum WidgetTimelinePolicy {
    public static let backstop: TimeInterval = 6 * 3600
    /// Never sooner than this, so a timeline whose only entry is "now" doesn't spin.
    public static let soonest: TimeInterval = 15 * 60

    public static func refreshDate(entries: [Date], now: Date) -> Date {
        let last = entries.filter { $0 > now }.max() ?? now.addingTimeInterval(backstop)
        let capped = min(last, now.addingTimeInterval(backstop))
        return max(capped, now.addingTimeInterval(soonest))
    }

    /// The moments a snapshot changes a widget by the clock alone: next midnight, a
    /// running fast's goal, each event's start (it leaves "next up"), and the stale
    /// moment for widgets that show it. Future only, sorted, `now` first.
    public static func entryDates(
        snapshot: WidgetSnapshot?, from now: Date, fastGoal: Bool = false, events: Bool = false,
        staleness: Bool = false, calendar: Calendar = .wellnessGregorian
    ) -> [Date] {
        var dates = WidgetSnapshotStore.timelineDates(from: now, calendar: calendar)
        if let s = snapshot {
            if fastGoal, let end = s.fasting?.active?.targetEnd { dates.append(end) }
            if events {
                let starts = s.nextEvents.map(\.scheduledAt) + (s.nextWorkouts ?? []).map(\.scheduledAt)
                dates += starts.map { $0.addingTimeInterval(1) }
            }
            if staleness { dates.append(s.staleAt) }
        }
        // Up to the later of the backstop and midnight: later moments come with the next timeline.
        let midnight = dates.count > 1 ? dates[1] : now
        let horizon = max(now.addingTimeInterval(backstop), midnight)
        return Set(dates.filter { $0 == now || ($0 > now && $0 <= horizon) }).sorted()
    }
}
