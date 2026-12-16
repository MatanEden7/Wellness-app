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
    /// The combined "Calories & macros" card (§25), medium and large only.
    case nutrition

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
        // The combined nutrition card needs the width: medium and large.
        var result: [HomeWidgetFamily] = kind == .nutrition ? [.medium] : [.small, .medium]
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
    /// The combined nutrition card's four readings (calories and macros).
    case nutrition(HomeNutritionReading)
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
        case .nutrition:
            return .nutrition(HomeNutritionReading.make(HomeWidgetInputs(snapshot: s, now: now, calendar: calendar)))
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
        case .calories, .protein, .carbs, .fat, .nutrition: .meals
        case .water, .steps, .activeEnergy, .heartRate, .quickLog, .fastTimer: .dashboard
        case .sleep, .lastNight: .sleep
        case .weight, .weightTrend, .insights: .analytics
        case .nextWorkout, .todaySchedule: .calendar
        case .todayWorkouts, .streak: .workouts
        }
    }

    /// Where a tap on the placed widget goes: an empty widget opens its one next action
    /// (`HomeWidgetReading.emptyLink`: log a meal, plan a workout, weigh in…), anything
    /// else the kind's screen (`deepLink`). Empty states with no single action (water
    /// off, no fast, Health not connected) keep the kind's screen.
    public func tapLink(_ content: HomeScreenWidgetContent) -> WellnessDeepLink {
        let empty: HomeWidgetEmpty?
        switch content {
        case .reading(let r): empty = r.empty
        case .nutrition(let n): empty = n.empty
        default: empty = nil
        }
        guard let empty else { return deepLink }
        let card: HomeCardKind = self == .nutrition ? .calories : homeCard
        return HomeWidgetReading.emptyLink(card, empty) ?? deepLink
    }
}

// MARK: - Smart Stack relevance

/// How much a widget wants the top of a Smart Stack right now (WidgetKit's
/// `TimelineEntryRelevance`, kept here as plain numbers so the rules are tested).
public struct HomeWidgetRelevance: Equatable, Sendable {
    /// 0…1; higher rises above the stack's other widgets.
    public var score: Float
    /// How long the score holds, seconds (0 = until the next entry).
    public var duration: TimeInterval

    public init(score: Float, duration: TimeInterval = 0) {
        self.score = score
        self.duration = duration
    }
}

public extension HomeScreenWidgetKind {
    /// When water starts asking for the top of the stack, and until when (local hours).
    static let waterAfternoon = 13..<21
    /// How long before a workout "next workout" rises.
    static let workoutLead: TimeInterval = 3600

    /// The moments a timeline needs an entry so relevance changes on time: an hour
    /// before the next workout, the start of the water afternoon.
    func relevanceDates(snapshot: WidgetSnapshot, from now: Date, calendar: Calendar = .wellnessGregorian) -> [Date] {
        switch self {
        case .nextWorkout:
            guard let start = snapshot.nextWorkouts?.first(where: { $0.scheduledAt > now })?.scheduledAt else { return [] }
            return [start.addingTimeInterval(-Self.workoutLead)].filter { $0 > now }
        case .water:
            // Wall-clock hours (not "midnight + n hours"), so a DST day's 23 or 25 hours
            // don't shift the window.
            return [Self.waterAfternoon.lowerBound, Self.waterAfternoon.upperBound]
                .compactMap { calendar.date(bySettingHour: $0, minute: 0, second: 0, of: now) }
                .filter { $0 > now }
        default:
            return []
        }
    }

    /// The Smart Stack rules (§25):
    /// - fasting timer: high while a fast runs, until it reaches its goal;
    /// - next workout: from an hour before it starts until it starts;
    /// - water: in the afternoon while under the goal, more the further behind;
    /// - everything else, or a widget that is off / locked: nil (no opinion).
    func relevance(content: HomeScreenWidgetContent, snapshot: WidgetSnapshot?, at now: Date,
                   calendar: Calendar = .wellnessGregorian) -> HomeWidgetRelevance? {
        guard case .reading(let reading) = content, reading.empty == nil, let s = snapshot else { return nil }
        switch self {
        case .fastTimer:
            guard let active = s.fasting?.active else { return nil }
            return HomeWidgetRelevance(score: 0.9, duration: max(active.targetEnd.timeIntervalSince(now), 0))
        case .nextWorkout:
            guard let start = s.nextWorkouts?.first(where: { $0.scheduledAt > now })?.scheduledAt else { return nil }
            let lead = start.timeIntervalSince(now)
            guard lead <= Self.workoutLead else { return nil }
            return HomeWidgetRelevance(score: 0.8, duration: lead)
        case .water:
            guard Self.waterAfternoon.contains(calendar.component(.hour, from: now)),
                  let glasses = s.waterGlasses, let goal = s.waterGoal, goal > 0, glasses < goal else { return nil }
            let behind = Float(goal - glasses) / Float(goal)
            return HomeWidgetRelevance(score: 0.4 + 0.4 * behind)
        default:
            return nil
        }
    }

    /// True when the user set this widget's edit menu but has no Pro Custom Home, so the
    /// widget draws the defaults: it then says so in one line instead of silently
    /// ignoring the choice.
    func settingsNeedPro(
        _ configured: HomeWidgetOptions, unlocked: Set<String>?,
        subscriptionEnabled: Bool = ReleaseScope.proSubscription,
        flagOn: (ProFeature) -> Bool = { $0.isFlagOn }
    ) -> Bool {
        let asked = (configured.showsRemaining && homeCard.supportsRemaining)
            || (configured.hidesTrend && homeCard.supportsTrend)
        return asked && effectiveOptions(
            configured, unlocked: unlocked, subscriptionEnabled: subscriptionEnabled, flagOn: flagOn) == .standard
    }
}

// MARK: - Controls (Control Center, Lock Screen, Action button)

/// Which iOS 18 controls the build offers. A widget bundle can't drop a control at run
/// time, so the extension compiles them in with one build setting,
/// `WELLNESS_WIDGET_CONTROLS = YES` (docs/RELEASE.md); a test keeps its project default
/// in step with these.
public enum WidgetControlsGate {
    /// "+1 glass of water", "Log a meal", "Log a favourite meal".
    public static let controls = ReleaseScope.showsWidgetControls && ReleaseScope.showsHomeEditor
    /// "Start / stop fast" also follows Pro fasting.
    public static let fastControl = controls && ReleaseScope.proFasting
}

// MARK: - VoiceOver

public extension HomeScreenWidgetKind {
    /// The words VoiceOver reads for this kind's number (`WidgetSpeech`).
    var speechUnit: WidgetSpeech.Unit {
        switch self {
        case .calories, .nutrition: .calories
        case .protein: .protein
        case .carbs: .carbs
        case .fat: .fat
        case .water: .waterGlasses
        case .steps: .steps
        case .activeEnergy: .activeCalories
        case .heartRate: .bpm
        case .sleep, .lastNight: .sleepHours
        case .weight, .weightTrend: .kg
        case .todayWorkouts: .workouts
        case .streak: .streakDays
        case .todaySchedule: .tasks
        case .fastTimer, .nextWorkout, .insights, .quickLog: .plain
        }
    }

    /// What VoiceOver reads on a Lock Screen form: "1,200 מתוך 2,670 קלוריות", the next
    /// workout and its time, a running fast's start and goal. nil = the reading has
    /// nothing a phrase can say (empty, text only): the shared view's own label stays.
    func spokenLabel(_ reading: HomeWidgetReading, locale: Locale, timeZone: TimeZone = .current) -> String? {
        guard reading.empty == nil else { return nil }
        switch self {
        case .fastTimer:
            guard let start = reading.date else { return nil }
            let end = reading.goal.map { start.addingTimeInterval($0 * 60) }
            return WidgetSpeech.fasting(since: start, goalAt: end, locale: locale, timeZone: timeZone)
        case .nextWorkout:
            return WidgetSpeech.nextWorkout(reading.text, at: reading.date, locale: locale, timeZone: timeZone)
        default:
            guard let value = reading.value else { return nil }
            // Sleep is drawn in hours; the reading keeps minutes for duration kinds.
            let hours = reading.unit == .duration
            return WidgetSpeech.value(
                hours ? value / 60 : value, goal: reading.progress == nil ? nil : reading.goal.map { hours ? $0 / 60 : $0 },
                unit: speechUnit, decimals: hours ? 1 : reading.unit.decimals, locale: locale)
        }
    }
}

// MARK: - Staleness

public extension WidgetSnapshot {
    /// After this long without the app writing, today's numbers may be behind (Health,
    /// another device): widgets say so instead of passing them off as current.
    static let staleAfter: TimeInterval = 6 * 3600

    func isStale(at now: Date) -> Bool { now.timeIntervalSince(updatedAt) >= Self.staleAfter }

    /// When a widget showing this snapshot should start saying it is stale.
    var staleAt: Date { updatedAt.addingTimeInterval(Self.staleAfter) }
}

public extension HomeScreenWidgetKind {
    /// Kinds whose number is "today so far" and can fall behind while the app is closed.
    /// Clocks and plans (fast, next workout, schedule) stay right on their own.
    var showsStaleness: Bool {
        switch self {
        case .calories, .protein, .carbs, .fat, .water, .nutrition, .steps, .activeEnergy, .heartRate,
             .todayWorkouts:
            true
        default:
            false
        }
    }

    /// True when the placed widget should add the "open the app to update" line.
    func isStale(_ content: HomeScreenWidgetContent, snapshot: WidgetSnapshot?, at now: Date) -> Bool {
        guard showsStaleness, let snapshot, snapshot.isStale(at: now) else { return false }
        switch content {
        case .reading(let r): return r.empty == nil
        case .nutrition(let n): return n.empty == nil
        default: return false
        }
    }
}

// MARK: - StandBy "Today" summary

/// What the "Today" StandBy widget shows (§25): calories, water, the fast and the next
/// workout, each only while its area is shown (and the fast while fasting is unlocked).
/// Rows keep a fixed order so a glance at the nightstand always finds them in place.
public struct StandBySummary: Equatable, Sendable {
    public struct Calories: Equatable, Sendable { public var kcal: Int; public var goal: Int }
    public struct Water: Equatable, Sendable { public var glasses: Int; public var goal: Int }
    public struct Fast: Equatable, Sendable { public var startedAt: Date; public var targetEnd: Date }
    public struct Workout: Equatable, Sendable { public var title: String; public var at: Date }

    public var calories: Calories?
    public var water: Water?
    /// nil = no fast running (or fasting off / locked).
    public var fast: Fast?
    /// Today's next planned workout still ahead; nil = none left today.
    public var workout: Workout?

    public var isEmpty: Bool { calories == nil && water == nil && fast == nil && workout == nil }

    public init(snapshot s: WidgetSnapshot, at now: Date, fastingUnlocked: Bool,
                calendar: Calendar = .wellnessGregorian) {
        calories = s.shows(.meals)
            ? Calories(kcal: Int(s.todayKcal.rounded()), goal: Int(s.kcalGoal.rounded())) : nil
        water = s.showsWater ? s.waterGlasses.map { Water(glasses: $0, goal: s.waterGoal ?? 0) } : nil
        fast = fastingUnlocked ? s.fasting?.active.map { Fast(startedAt: $0.startedAt, targetEnd: $0.targetEnd) } : nil
        workout = s.shows(.workouts)
            ? (s.nextWorkouts ?? []).first {
                $0.scheduledAt > now && calendar.isDate($0.scheduledAt, inSameDayAs: now)
            }.map { Workout(title: $0.title, at: $0.scheduledAt) }
            : nil
    }
}

// MARK: - The widget gallery

/// Every widget the extension holds, by kind, and the sizes it offers in the iOS gallery
/// (none = not in the gallery). Each widget's `supportedFamilies` reads this, so one test
/// pins what a build exposes: with every flag at its default, only the widgets that
/// shipped before F6 (`preF6`). Live Activities and controls aren't gallery widgets.
public enum WidgetGallery {
    /// The widgets of the first release (before Custom Home, F6), with their sizes.
    public static let preF6: [String: [HomeWidgetFamily]] = [
        "TodayWidget": [.small, .medium],
        "NextUpWidget": [.medium],
        "WeekWidget": [.large],
        "StreakWidget": [.small],
        "LockScreenCalorie": [.circular],
        "LockScreenNextEvent": [.rectangular],
        "LockScreenStreak": [.inline],
    ]
    /// Custom Home Pro (H5) widgets.
    public static let customHomeKinds: [String: [HomeWidgetFamily]] = [
        "TodayCustomWidget": [.small, .medium],
        "MyStatsWidget": [.small, .medium, .large],
    ]
    /// Free widgets that come with the Home editor.
    public static let homeEditorKinds: [String: [HomeWidgetFamily]] = [
        "Home.favoriteMeals": [.medium, .large],
        "Home.todayStandBy": [.small, .medium],
    ]
    /// Pre-F6 Lock Screen widgets that a Home kind replaces once the editor is on.
    static let replacedByHomeKinds: Set<String> = ["LockScreenCalorie", "LockScreenStreak"]

    /// Every widget kind in the extension.
    public static var allKinds: Set<String> {
        Set(preF6.keys).union(customHomeKinds.keys).union(homeEditorKinds.keys)
            .union(HomeScreenWidgetKind.allCases.map(\.widgetKind))
    }

    /// The sizes `kind` offers. `customHome`: the Custom Home Pro widgets are available
    /// (`WidgetFeatureGate.customHome`); `unlocked` etc. as in `HomeScreenWidgetGate`.
    public static func families(
        _ kind: String, homeEditor: Bool = HomeScreenWidgetGate.enabled(), customHome: Bool,
        unlocked: Set<String>?, subscriptionEnabled: Bool = ReleaseScope.proSubscription,
        flagOn: (ProFeature) -> Bool = { $0.isFlagOn }
    ) -> [HomeWidgetFamily] {
        if let home = HomeScreenWidgetKind.allCases.first(where: { $0.widgetKind == kind }) {
            return HomeScreenWidgetGate.families(home, enabled: homeEditor, unlocked: unlocked,
                                                 subscriptionEnabled: subscriptionEnabled, flagOn: flagOn)
        }
        if let sizes = preF6[kind] { return homeEditor && replacedByHomeKinds.contains(kind) ? [] : sizes }
        if let sizes = customHomeKinds[kind] { return customHome ? sizes : [] }
        if let sizes = homeEditorKinds[kind] { return homeEditor ? sizes : [] }
        return []
    }

    /// With the build's flags and the Pro state the app shared (the extension's call).
    public static func families(_ kind: String, defaults: UserDefaults? = nil) -> [HomeWidgetFamily] {
        let unlocked = WidgetProState.load(defaults: defaults)
        return families(kind, customHome: WidgetFeatureGate.customHome(unlocked: unlocked), unlocked: unlocked)
    }

    /// What the gallery offers: kind → sizes, widgets with no size left out.
    public static func offered(
        homeEditor: Bool, customHome: Bool, unlocked: Set<String>?,
        subscriptionEnabled: Bool = ReleaseScope.proSubscription,
        flagOn: (ProFeature) -> Bool = { $0.isFlagOn }
    ) -> [String: [HomeWidgetFamily]] {
        var result: [String: [HomeWidgetFamily]] = [:]
        for kind in allKinds {
            let sizes = families(kind, homeEditor: homeEditor, customHome: customHome, unlocked: unlocked,
                                 subscriptionEnabled: subscriptionEnabled, flagOn: flagOn)
            if !sizes.isEmpty { result[kind] = sizes }
        }
        return result
    }
}
