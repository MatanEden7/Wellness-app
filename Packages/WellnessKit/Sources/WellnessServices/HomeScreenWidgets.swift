import Foundation
import WellnessModels

// Home Screen and Lock Screen widgets for every in-app Home widget (§25). One iOS
// widget per kind, so each shows in the iOS widget gallery under its own name. This
// file is the pure part: which kinds exist, when each is offered, and what each
// shows from the shared snapshot. The WidgetKit views live in the extension
// (`Widgets/HomeScreenWidgets.swift`).

/// One Home Screen widget kind. The raw value is part of the WidgetKit kind string
/// (`widgetKind`): never rename one, or placed widgets go blank.
public enum HomeScreenWidgetKind: String, CaseIterable, Sendable, Codable {
    case calories, protein, carbs, fat, water
    case steps, sleep, weight, weightTrend
    case nextWorkout, todayWorkouts
    case streak, lastNight
    case fastTimer, quickLog

    /// The WidgetKit kind string.
    public var widgetKind: String { "Home.\(rawValue)" }

    /// The in-app Home card it mirrors.
    public var homeCard: HomeCardKind {
        switch self {
        case .calories, .protein, .carbs, .fat: .macroRings
        case .water: .water
        case .steps: .steps
        case .sleep: .sleepStat
        case .weight: .weightStat
        case .weightTrend: .weightTrend
        case .nextWorkout: .nextWorkout
        case .todayWorkouts: .workoutsStat
        case .streak: .streak
        case .lastNight: .lastNightSleep
        case .fastTimer: .fasting
        case .quickLog: .quickLog
        }
    }

    /// The "What to show" area it belongs to (§22); nil for kinds with their own switch.
    public var area: AppArea? {
        switch self {
        case .calories, .protein, .carbs, .fat: .meals
        case .sleep, .lastNight: .sleep
        case .weight, .weightTrend: .bodyWeight
        case .nextWorkout, .todayWorkouts, .streak: .workouts
        case .water, .steps, .fastTimer, .quickLog: nil
        }
    }

    /// The Pro feature the kind itself needs (the fasting timer is Pro F5).
    public var proFeature: ProFeature? { self == .fastTimer ? .fasting : nil }

    /// Also offered on the Lock Screen (circular, rectangular, inline).
    public var onLockScreen: Bool {
        switch self {
        case .calories, .protein, .water, .steps, .fastTimer, .nextWorkout, .streak: true
        default: false
        }
    }

    /// Kinds whose large size needs Pro Custom Home: in the app, sizes beyond a card's
    /// natural one are Pro (H3), and the Home Screen follows. Small and medium are free.
    public static let largeIsPro = true
}

/// The Home Screen widget sizes, without WidgetKit (tested on macOS).
public enum HomeWidgetFamily: String, CaseIterable, Sendable {
    case small, medium, large
    case circular, rectangular, inline

    public var isLockScreen: Bool { self == .circular || self == .rectangular || self == .inline }
}

/// Which Home Screen widget kinds the gallery offers, and in which sizes.
public enum HomeScreenWidgetGate {
    /// The Home Screen widgets ship with the in-app widgets (`showsHomeEditor`).
    public static func enabled(flag: Bool = ReleaseScope.showsHomeEditor) -> Bool { flag }

    /// Whether the user has `feature`, as the app last shared it (`WidgetProState`),
    /// with the rule of `ProFeatures.resolved`: flag off → never; subscription off →
    /// the flag decides.
    public static func unlocked(
        _ feature: ProFeature, unlocked: Set<String>?,
        subscriptionEnabled: Bool = ReleaseScope.proSubscription,
        flagOn: (ProFeature) -> Bool = { $0.isFlagOn }
    ) -> Bool {
        guard flagOn(feature) else { return false }
        guard subscriptionEnabled else { return true }
        return unlocked?.contains(feature.rawValue) ?? false
    }

    /// The sizes the gallery offers for `kind`. Empty = not in the gallery.
    /// - feature off: none.
    /// - a Pro kind (fasting) whose feature flag is off: none; flag on but locked: still
    ///   offered, and the placed widget shows its Pro note (as the in-app gallery does).
    /// - large: only with Pro Custom Home.
    public static func families(
        _ kind: HomeScreenWidgetKind, enabled: Bool = enabled(), unlocked: Set<String>?,
        subscriptionEnabled: Bool = ReleaseScope.proSubscription,
        flagOn: (ProFeature) -> Bool = { $0.isFlagOn }
    ) -> [HomeWidgetFamily] {
        guard enabled else { return [] }
        if let pro = kind.proFeature, !flagOn(pro) { return [] }
        var result: [HomeWidgetFamily] = [.small, .medium]
        if !HomeScreenWidgetKind.largeIsPro
            || Self.unlocked(.customHome, unlocked: unlocked, subscriptionEnabled: subscriptionEnabled, flagOn: flagOn) {
            result.append(.large)
        }
        if kind.onLockScreen { result += [.circular, .rectangular, .inline] }
        return result
    }
}

/// A number with its unit, as a widget shows it.
public enum HomeScreenWidgetUnit: String, Sendable, Equatable {
    case kcal, grams, glasses, steps, hours, kg, days, workouts
}

/// One metric ready to draw.
public struct HomeScreenWidgetMetric: Equatable, Sendable {
    public var value: Double
    public var goal: Double?
    public var unit: HomeScreenWidgetUnit

    public init(value: Double, goal: Double? = nil, unit: HomeScreenWidgetUnit) {
        self.value = value
        self.goal = goal
        self.unit = unit
    }

    /// 0…1 toward the goal; nil without one.
    public var progress: Double? {
        guard let goal, goal > 0 else { return nil }
        return min(max(value / goal, 0), 1)
    }

    /// What is left to the goal (never negative); nil without one.
    public var remaining: Double? { goal.map { max($0 - value, 0) } }
}

/// What a Home Screen widget shows, from the snapshot. One case per shape of content,
/// so the views and the Lock Screen variants switch on it.
public enum HomeWidgetContent: Equatable, Sendable {
    /// A number toward (or without) a goal.
    case metric(HomeScreenWidgetMetric)
    /// The weight trend: points oldest first, and the change over them.
    case trend(points: [WidgetWeightPoint], changeKg: Double)
    /// The next planned workout.
    case event(WidgetEvent)
    /// A fast is running.
    case fastRunning(WidgetFasting.Active)
    /// No fast running; the next one would last `targetMinutes`.
    case fastIdle(targetMinutes: Int)
    /// The quick-log buttons that apply now.
    case quickLog(HomeWidgetQuickLog)
    /// Nothing to show yet (no data today, nothing planned).
    case empty
    /// The widget's area or feature is off for this user (it stays placed but blank).
    case hidden
    /// Needs Pro the user doesn't have.
    case locked(ProFeature)
    /// The app hasn't written a snapshot yet (before onboarding).
    case noSnapshot
}

/// The quick-log buttons a widget shows.
public struct HomeWidgetQuickLog: Equatable, Sendable {
    public var water: Bool
    public var meal: Bool
    public var weight: Bool
    public var fast: Bool

    public init(water: Bool, meal: Bool, weight: Bool, fast: Bool) {
        self.water = water
        self.meal = meal
        self.weight = weight
        self.fast = fast
    }

    public var isEmpty: Bool { !(water || meal || weight || fast) }
}

public extension HomeScreenWidgetKind {
    /// What the widget shows at `now`, drawn at `family`. `unlocked` is the Pro state the
    /// app shared (`WidgetProState.load`).
    func content(
        snapshot: WidgetSnapshot?, family: HomeWidgetFamily = .small, at now: Date,
        unlocked: Set<String>?, subscriptionEnabled: Bool = ReleaseScope.proSubscription,
        flagOn: (ProFeature) -> Bool = { $0.isFlagOn },
        calendar: Calendar = .wellnessGregorian
    ) -> HomeWidgetContent {
        func has(_ feature: ProFeature) -> Bool {
            HomeScreenWidgetGate.unlocked(
                feature, unlocked: unlocked, subscriptionEnabled: subscriptionEnabled, flagOn: flagOn)
        }
        if let pro = proFeature, !has(pro) { return flagOn(pro) ? .locked(pro) : .hidden }
        if family == .large, HomeScreenWidgetKind.largeIsPro, !has(.customHome) {
            return flagOn(.customHome) ? .locked(.customHome) : .hidden
        }
        guard let s = snapshot else { return .noSnapshot }
        if let area, !s.shows(area) { return .hidden }

        switch self {
        case .calories:
            return .metric(HomeScreenWidgetMetric(value: s.todayKcal, goal: positive(s.kcalGoal), unit: .kcal))
        case .protein:
            return .metric(HomeScreenWidgetMetric(value: s.todayProtein, goal: positive(s.proteinGoal), unit: .grams))
        case .carbs:
            return .metric(HomeScreenWidgetMetric(value: s.todayCarbs, unit: .grams))
        case .fat:
            return .metric(HomeScreenWidgetMetric(value: s.todayFat, unit: .grams))
        case .water:
            guard s.showsWater, let glasses = s.waterGlasses else { return .hidden }
            return .metric(HomeScreenWidgetMetric(value: Double(glasses), goal: s.waterGoal.map(Double.init), unit: .glasses))
        case .steps:
            guard let steps = s.steps else { return .empty }
            return .metric(HomeScreenWidgetMetric(value: Double(steps), unit: .steps))
        case .sleep, .lastNight:
            guard let minutes = s.lastNightMinutes else { return .empty }
            return .metric(HomeScreenWidgetMetric(
                value: Double(minutes) / 60, goal: s.sleepGoalHours.flatMap(positive), unit: .hours))
        case .weight:
            guard let kg = s.weightKg else { return .empty }
            return .metric(HomeScreenWidgetMetric(value: kg, unit: .kg))
        case .weightTrend:
            guard let points = s.weightTrend, points.count >= 2, let first = points.first, let last = points.last
            else { return .empty }
            return .trend(points: points, changeKg: last.kg - first.kg)
        case .nextWorkout:
            guard let next = s.nextWorkouts?.first(where: { $0.scheduledAt >= now }) else { return .empty }
            return .event(next)
        case .todayWorkouts:
            let done = s.todayWorkoutsDone ?? 0
            let planned = s.todayWorkoutsPlanned ?? 0
            return .metric(HomeScreenWidgetMetric(
                value: Double(done), goal: planned > 0 ? Double(max(planned, done)) : nil, unit: .workouts))
        case .streak:
            return .metric(HomeScreenWidgetMetric(value: Double(s.workoutStreak), unit: .days))
        case .fastTimer:
            guard let fasting = s.fasting else { return .hidden }
            if let active = fasting.active { return .fastRunning(active) }
            return .fastIdle(targetMinutes: fasting.nextTargetMinutes)
        case .quickLog:
            let log = HomeWidgetQuickLog(
                water: s.showsWater && (s.waterGlasses ?? 0) < WaterDay.maxGlasses,
                meal: s.shows(.meals),
                weight: s.shows(.bodyWeight),
                fast: s.fasting != nil && has(.fasting))
            return log.isEmpty ? .hidden : .quickLog(log)
        }
    }

    /// The deep link a tap on the widget opens.
    var deepLink: WellnessDeepLink {
        switch self {
        case .calories, .protein, .carbs, .fat: .meals
        case .water, .steps, .quickLog, .fastTimer: .dashboard
        case .sleep, .lastNight: .sleep
        case .weight, .weightTrend: .analytics
        case .nextWorkout: .calendar
        case .todayWorkouts, .streak: .workouts
        }
    }
}

private func positive(_ value: Double) -> Double? { value > 0 ? value : nil }
