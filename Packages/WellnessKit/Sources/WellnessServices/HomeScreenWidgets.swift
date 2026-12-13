import Foundation
import WellnessModels

// Home Screen and Lock Screen widgets for every in-app Home widget (§25). One iOS
// widget per kind, so each shows in the iOS widget gallery under its own name. This
// file is the pure part: which kinds exist, when each is offered, and what each
// shows from the shared snapshot. The WidgetKit views live in the extension
// (`Widgets/HomeScreenWidgets.swift`).

/// One Home Screen widget kind: every single-metric Home widget (`HomeCardKind`, not
/// the parked combined cards). The raw value is the Home widget's own stable id, and
/// part of the WidgetKit kind string (`widgetKind`): never rename one, or placed
/// widgets go blank.
public enum HomeScreenWidgetKind: String, CaseIterable, Sendable, Codable {
    case calories, protein, carbs, fat, water
    case todaySchedule, nextWorkout
    case fastTimer = "fasting"
    case todayWorkouts = "stat.workouts"
    case streak
    case sleep = "stat.sleep"
    case lastNight = "lastNightSleep"
    case weight = "stat.weight"
    case weightTrend
    case steps, activeEnergy, heartRate
    case insights, quickLog

    /// The WidgetKit kind string.
    public var widgetKind: String { "Home.\(rawValue)" }

    /// The in-app Home widget it mirrors (same id).
    public var homeCard: HomeCardKind {
        // Every case's raw value is a `HomeCardKind` id (tested).
        HomeCardKind(rawValue: rawValue) ?? .calories
    }

    /// The "What to show" areas it belongs to (§22), as in the app.
    public var areas: Set<AppArea> { homeCard.areas }

    /// The Pro feature the kind itself needs (the fasting timer is Pro F5).
    public var proFeature: ProFeature? { self == .fastTimer ? .fasting : nil }

    /// Has per-widget settings ("show what's left", "hide the trend"; Pro), as in the app.
    public var hasSettings: Bool { homeCard.hasSettings }

    /// The settings a placed widget uses: what the user configured while Pro Custom
    /// Home is unlocked, the defaults otherwise (as the app ignores them without Pro).
    /// Settings a kind doesn't support are dropped.
    public func effectiveOptions(
        _ configured: HomeWidgetOptions, unlocked: Set<String>?,
        subscriptionEnabled: Bool = ReleaseScope.proSubscription,
        flagOn: (ProFeature) -> Bool = { $0.isFlagOn }
    ) -> HomeWidgetOptions {
        guard HomeScreenWidgetGate.unlocked(
            .customHome, unlocked: unlocked, subscriptionEnabled: subscriptionEnabled, flagOn: flagOn)
        else { return .standard }
        return HomeWidgetOptions(
            showsRemaining: configured.showsRemaining && homeCard.supportsRemaining,
            hidesTrend: configured.hidesTrend && homeCard.supportsTrend)
    }

    /// Also offered on the Lock Screen (circular, rectangular, inline).
    public var onLockScreen: Bool {
        switch self {
        case .calories, .protein, .water, .steps, .fastTimer, .nextWorkout, .streak: true
        default: false
        }
    }

    /// Whether large needs Pro Custom Home. No: in the app sizes are free (Pro is
    /// extra pages and widget settings), and the Home Screen follows.
    public static let largeIsPro = false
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

/// What a Home Screen widget shows. The numbers are the in-app widget's own reading
/// (`HomeWidgetReading.make`), so both draw the same thing; the other cases are the
/// states only a placed iOS widget has.
public enum HomeScreenWidgetContent: Equatable, Sendable {
    /// The Home widget's reading (which may itself be a clean "nothing yet").
    case reading(HomeWidgetReading)
    /// The quick-log buttons that apply now.
    case quickLog(HomeWidgetQuickLog)
    /// The widget's area or feature is off for this user (it stays placed but says so).
    case hidden
    /// Needs Pro the user doesn't have.
    case locked(ProFeature)
    /// The app hasn't written a snapshot yet (before onboarding).
    case noSnapshot

    public var reading: HomeWidgetReading? {
        if case .reading(let r) = self { return r }
        return nil
    }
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
        options: HomeWidgetOptions = .standard,
        calendar: Calendar = .wellnessGregorian
    ) -> HomeScreenWidgetContent {
        func has(_ feature: ProFeature) -> Bool {
            HomeScreenWidgetGate.unlocked(
                feature, unlocked: unlocked, subscriptionEnabled: subscriptionEnabled, flagOn: flagOn)
        }
        if let pro = proFeature, !has(pro) { return flagOn(pro) ? .locked(pro) : .hidden }
        if family == .large, HomeScreenWidgetKind.largeIsPro, !has(.customHome) {
            return flagOn(.customHome) ? .locked(.customHome) : .hidden
        }
        guard let s = snapshot else { return .noSnapshot }
        guard areas.allSatisfy(s.shows) else { return .hidden }

        switch self {
        case .water where !s.showsWater:
            return .hidden
        case .fastTimer where s.fasting == nil:
            return .hidden
        case .quickLog:
            let log = HomeWidgetQuickLog(
                water: s.showsWater && (s.waterGlasses ?? 0) < WaterDay.maxGlasses,
                meal: s.shows(.meals),
                weight: s.shows(.bodyWeight),
                fast: s.fasting != nil && has(.fasting))
            return log.isEmpty ? .hidden : .quickLog(log)
        default:
            let options = effectiveOptions(
                options, unlocked: unlocked, subscriptionEnabled: subscriptionEnabled, flagOn: flagOn)
            return .reading(HomeWidgetReading.make(
                homeCard, HomeWidgetInputs(snapshot: s, now: now, calendar: calendar), options: options))
        }
    }

    /// The deep link a tap on the widget opens.
    var deepLink: WellnessDeepLink {
        switch self {
        case .calories, .protein, .carbs, .fat: .meals
        case .water, .steps, .activeEnergy, .heartRate, .quickLog, .fastTimer: .dashboard
        case .sleep, .lastNight: .sleep
        case .weight, .weightTrend, .insights: .analytics
        case .nextWorkout, .todaySchedule: .calendar
        case .todayWorkouts, .streak: .workouts
        }
    }
}
