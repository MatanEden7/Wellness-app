import Foundation
import WellnessModels
import WellnessDomain

/// One part of the app the user can hide under Settings → "What to show" (L14,
/// `docs/FEATURE_BRIEFS.md` §22). Water and vitamins have their own switches
/// (`Preferences.waterTrackingEnabled` / `micronutrientsEnabled`) and are not areas here.
public enum AppArea: String, CaseIterable, Sendable, Hashable, Codable {
    case meals, workouts, sleep, bodyWeight, schedule, insights

    /// The three areas with a tab of their own; at least one always stays shown.
    public static let main: [AppArea] = [.meals, .workouts, .sleep]

    public var isMain: Bool { Self.main.contains(self) }

    /// The `UserDefaults` key of this area's switch (`true` = shown; missing = shown).
    public var storageKey: String { "area_\(rawValue)_shown" }

    /// The area whose reminders a calendar event of `type` belongs to.
    public init(_ type: EventType) {
        switch type {
        case .meal: self = .meals
        case .workout: self = .workouts
        case .sleep: self = .sleep
        }
    }
}

/// Which areas the user shows. Pure value: every "is this on?" question the app asks
/// — tabs, Home cards, reminders, insights, widget lines, Live Activities — is
/// answered here so it is unit-tested in one place.
///
/// Off = hidden **and quiet**, never deleted: the data stays and turning an area on
/// again brings it back as it was. At least one of Meals / Workouts / Sleep is
/// always shown; `init` repairs a stored state that breaks that rule.
public struct AreaChoices: Equatable, Hashable, Sendable {
    /// The areas switched off.
    public private(set) var hidden: Set<AppArea>

    public init(hidden: Set<AppArea> = []) {
        var hidden = hidden
        // Never every main area off: a backup or a stray write can't leave the app
        // with nothing but Home. Meals comes back first (the most common single use).
        if AppArea.main.allSatisfy(hidden.contains) { hidden.remove(.meals) }
        self.hidden = hidden
    }

    /// Everything shown: the default, existing users, and the app with the flag off.
    public static let allOn = AreaChoices()

    /// What the app uses: the stored choices while `ReleaseScope.showsAreaChoices`
    /// is on, everything shown otherwise (today's behaviour exactly).
    public static func effective(
        stored: AreaChoices, featureOn: Bool = ReleaseScope.showsAreaChoices
    ) -> AreaChoices {
        featureOn ? stored : .allOn
    }

    public func shows(_ area: AppArea) -> Bool { !hidden.contains(area) }

    public var meals: Bool { shows(.meals) }
    public var workouts: Bool { shows(.workouts) }
    public var sleep: Bool { shows(.sleep) }
    public var bodyWeight: Bool { shows(.bodyWeight) }
    public var schedule: Bool { shows(.schedule) }
    public var insights: Bool { shows(.insights) }

    /// The main areas shown, in tab order.
    public var shownMainAreas: [AppArea] { AppArea.main.filter(shows) }

    /// Whether `area`'s switch may be turned off now: false only for the last main
    /// area still shown (its switch is disabled, with a reason).
    public func canHide(_ area: AppArea) -> Bool {
        guard area.isMain, shows(area) else { return true }
        return shownMainAreas.count > 1
    }

    /// `area` shown or hidden. Hiding the last main area is refused (unchanged).
    public func setting(_ area: AppArea, shown: Bool) -> AreaChoices {
        if shown { var h = hidden; h.remove(area); return AreaChoices(hidden: h) }
        guard canHide(area) else { return self }
        var h = hidden
        h.insert(area)
        return AreaChoices(hidden: h)
    }

    // MARK: - Reminders

    /// Reminders for a calendar event of `type`: its area and the schedule are shown.
    public func remindsFor(_ type: EventType) -> Bool {
        schedule && shows(AppArea(type))
    }

    /// The daily sleep reminder from Settings (not a calendar event): Sleep shown.
    public var remindsSleepDaily: Bool { sleep }

    // MARK: - Insights

    /// Every area an insight of `kind` is about. Cross-area insights need all of them.
    /// The logging streak (`consistencyWin`) counts any area, so it needs none.
    public static func areas(for kind: InsightKind) -> Set<AppArea> {
        switch kind {
        case .plateau, .personalBest, .volumeDrop, .neglectedMuscle,
             .bestTrainingTime, .bestTrainingDay: [.workouts]
        case .proteinShortfall, .calorieDrift: [.meals]
        case .sleepDebt: [.sleep]
        case .consistencyWin: []
        case .sleepPerformance: [.sleep, .workouts]
        case .proteinStrength: [.meals, .workouts]
        case .consistencyWeight: [.workouts, .bodyWeight]
        }
    }

    /// Whether an insight of `kind` may be shown: every area it is about is shown.
    public func allows(_ kind: InsightKind) -> Bool {
        Self.areas(for: kind).allSatisfy(shows)
    }

    /// `insights` without the ones about a hidden area, order kept.
    public func filter(_ insights: [Insight]) -> [Insight] {
        insights.filter { allows($0.kind) }
    }

    /// The Home insights card: Insights shown (Analytics keeps them either way).
    public var showsHomeInsights: Bool { insights }

    // MARK: - Live Activities

    /// A Live Activity for a running workout.
    public var workoutLiveActivity: Bool { workouts }
    /// A Live Activity for a sleep in progress.
    public var sleepLiveActivity: Bool { sleep }
}

// MARK: - Storage

public extension Preferences {
    /// The user's "What to show" switches as stored (missing key = shown). Read
    /// `AreaChoices.effective(stored:)` for what the app should use.
    var areaChoices: AreaChoices {
        get { AreaChoices(hidden: Set(AppArea.allCases.filter { !areaShown($0) })) }
        set {
            for area in AppArea.allCases { setAreaShown(area, newValue.shows(area)) }
        }
    }
}

// MARK: - Weekly summary and widgets

public extension AreaChoices {
    /// `summary` with only the shown areas' numbers (workouts, calories, weight);
    /// nil when nothing shown is left to say.
    func limit(_ summary: WeeklySummary) -> WeeklySummary? {
        let workouts = self.workouts ? summary.workouts : 0
        let kcal = meals ? summary.averageKcal : nil
        let weight = bodyWeight ? summary.weightChangeKg : nil
        guard workouts > 0 || kcal != nil || weight != nil else { return nil }
        return WeeklySummary(
            workouts: workouts, averageKcal: kcal, weightChangeKg: weight,
            loggedDays: summary.loggedDays, metWorkoutGoal: self.workouts && summary.metWorkoutGoal)
    }

    /// The widget snapshot with hidden areas left out: their lines (`hiddenAreas`),
    /// their upcoming events (all of them with the schedule hidden), their marks in
    /// the week strip and the workout streak.
    func apply(to snapshot: WidgetSnapshot) -> WidgetSnapshot {
        var s = snapshot
        s.hiddenAreas = hidden.isEmpty ? nil : hidden.map(\.rawValue).sorted()
        s.nextEvents = schedule
            ? snapshot.nextEvents.filter { EventType(rawValue: $0.type).map { shows(AppArea($0)) } ?? true }
            : []
        s.weekAdherence = snapshot.weekAdherence.map {
            WidgetDayStatus(dayOfWeek: $0.dayOfWeek,
                            mealsLogged: meals && $0.mealsLogged,
                            workoutDone: workouts && $0.workoutDone,
                            sleepLogged: sleep && $0.sleepLogged)
        }
        if !workouts {
            s.workoutStreak = 0; s.lastWorkoutDate = nil
            s.nextWorkouts = nil; s.todayWorkoutsDone = nil; s.todayWorkoutsPlanned = nil
        }
        if !sleep { s.lastNightMinutes = nil; s.lastNightEndedAt = nil }
        if !schedule { s.todayEventsDone = nil; s.todayEventsTotal = nil }
        if !insights { s.insight = nil }
        if !meals { s.favoriteMeals = nil }
        if !bodyWeight { s.weightKg = nil; s.weightRecordedAt = nil; s.weightTrend = nil }
        return s
    }
}

// MARK: - Monthly report

public extension AreaChoices {
    /// Whether a monthly-report highlight is about shown areas only.
    func allows(_ highlight: MonthlyHighlight) -> Bool {
        switch highlight {
        case .moreWorkouts, .records: workouts
        case .moreCompleteDays: meals
        case .moreSleep: sleep
        case .weightTowardGoal, .weightSteady: bodyWeight
        }
    }
}

// MARK: - First plan

public extension AreaChoices {
    /// The first plan's calendar events, setup after onboarding: none for an area the
    /// person doesn't track (no workout plan without Workouts, no meal plan without
    /// Meals). Templates are still built, so turning an area on later finds them.
    func plan(_ events: [ScheduledEvent]) -> [ScheduledEvent] {
        events.filter { shows(AppArea($0.type)) }
    }
}
