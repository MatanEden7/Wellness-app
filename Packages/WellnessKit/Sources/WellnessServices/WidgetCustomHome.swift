import Foundation
import WellnessModels

// Custom Home for the iOS widgets (§25 H5–H6). Everything here is pure or works on
// a `UserDefaults` it is handed, so it is tested on macOS; the WidgetKit and App
// Intents glue lives in the widget extension (`Widgets/`).

// MARK: - Feature gates

/// Which Custom Home parts the widgets show. The widget extension can't see the
/// app's environment (`\.proFeatures`), so the Pro part reads the resolved state the
/// app shares through the app group (`WidgetProState`), with the same rule as
/// `ProFeatures.resolved`.
public enum WidgetFeatureGate {
    /// `ProFeature` raw value of the Custom Home Pro extras (`ReleaseScope.proCustomHome`).
    public static let customHomeFeatureId = "customHome"

    /// H6: "+1 glass", "Weigh in" and "Mark done" buttons on the widgets. Free.
    public static func interactiveButtons(flag: Bool = ReleaseScope.showsHomeEditor) -> Bool { flag }

    /// H5: the Today widget's "which numbers" configuration and the "My stats" widget.
    /// - flag off: never.
    /// - subscription off: the flag alone decides (as `ProFeatures.resolved`).
    /// - otherwise: only while the app last shared that the user has the feature.
    public static func customHome(
        flag: Bool = ReleaseScope.proCustomHome,
        subscriptionEnabled: Bool = ReleaseScope.proSubscription,
        unlocked: Set<String>?
    ) -> Bool {
        guard flag else { return false }
        guard subscriptionEnabled else { return true }
        return unlocked?.contains(customHomeFeatureId) ?? false
    }

    /// `customHome` with the build's flags and the state the app shared.
    public static func customHome(defaults: UserDefaults? = nil) -> Bool {
        customHome(unlocked: WidgetProState.load(defaults: defaults))
    }
}

/// The Pro features the user has, as the app resolved them, shared with the widget
/// extension through the app group. Written by the app whenever `ProFeatures`
/// changes; nil until the app has run once.
public enum WidgetProState {
    static let key = "widget_pro_unlocked"

    /// The raw values of the features `features` has unlocked.
    public static func unlockedIds(_ features: ProFeatures) -> Set<String> {
        Set(ProFeature.allCases.filter(features.isEnabled).map(\.rawValue))
    }

    /// Saves what `features` unlocks. Returns true when it changed (reload widgets).
    @discardableResult
    public static func save(_ features: ProFeatures, defaults: UserDefaults? = nil) -> Bool {
        guard let d = WidgetSnapshotStore.shared(defaults) else { return false }
        let ids = unlockedIds(features)
        if load(defaults: defaults) == ids { return false }
        d.set(ids.sorted(), forKey: key)
        return true
    }

    public static func load(defaults: UserDefaults? = nil) -> Set<String>? {
        (WidgetSnapshotStore.shared(defaults)?.array(forKey: key) as? [String]).map(Set.init)
    }

    public static func clear(defaults: UserDefaults? = nil) {
        WidgetSnapshotStore.shared(defaults)?.removeObject(forKey: key)
    }
}

// MARK: - H6: widget buttons → the app

/// One tap on a widget button, waiting for the app. The widget extension can't
/// reach the SwiftData store, so it records the tap in the app group; the widgets
/// show it at once (`WidgetActionQueue.apply`) and the app writes it into the real
/// stores the next time it is active (`WidgetActionInbox`).
public struct WidgetAction: Codable, Equatable, Sendable, Identifiable {
    public enum Kind: Codable, Equatable, Sendable {
        /// +1 glass of water on `day`.
        case addWater
        /// One occurrence (`day`) of a calendar event marked done.
        case markDone(eventId: String)
        /// A fast started at `at`, planned for `targetMinutes` (Pro F5).
        case startFast(targetMinutes: Int)
        /// The running fast ended at `at`.
        case stopFast
        /// A favourite meal (template id) logged at `at` from the widget or a control;
        /// its numbers ride along so the widget's totals move at once.
        case logMeal(templateId: String, kcal: Double, protein: Double, carbs: Double, fat: Double)
    }

    public var id: String
    public var kind: Kind
    /// The day the tap belongs to (a glass tapped at 23:59 counts for that day).
    public var day: LocalDate
    public var at: Date

    public init(id: String = UUID().uuidString, kind: Kind, day: LocalDate, at: Date) {
        self.id = id
        self.kind = kind
        self.day = day
        self.at = at
    }

    public static func addWater(at date: Date, calendar: Calendar = .wellnessGregorian) -> WidgetAction {
        WidgetAction(kind: .addWater, day: LocalDate(date, calendar: calendar), at: date)
    }

    /// "Mark done" for a widget event (`WidgetEvent.id` = "eventId|yyyy-MM-dd").
    /// Nil for an id that isn't one.
    public static func markDone(widgetEventId: String, at date: Date) -> WidgetAction? {
        guard let key = WidgetEventKey(widgetEventId) else { return nil }
        return WidgetAction(kind: .markDone(eventId: key.eventId), day: key.day, at: date)
    }
}

/// `WidgetEvent.id` taken apart: the event and the day of its occurrence.
public struct WidgetEventKey: Equatable, Sendable {
    public var eventId: String
    public var day: LocalDate

    public init(eventId: String, day: LocalDate) {
        self.eventId = eventId
        self.day = day
    }

    /// Parses "eventId|yyyy-MM-dd" (the form `WidgetSnapshotBuilder.nextEvents` writes).
    public init?(_ widgetEventId: String) {
        guard let bar = widgetEventId.lastIndex(of: "|") else { return nil }
        let id = String(widgetEventId[..<bar])
        let parts = widgetEventId[widgetEventId.index(after: bar)...].split(separator: "-").compactMap { Int($0) }
        guard !id.isEmpty, parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        self.init(eventId: id, day: LocalDate(year: parts[0], month: parts[1], day: parts[2]))
    }

    public var widgetEventId: String { "\(eventId)|\(day)" }
}

/// The taps the app hasn't picked up yet, kept in the app group.
///
/// Two processes write here — the widget extension appends, the app removes — so the
/// queue never rewrites a shared list (a read-modify-write would lose a tap made while
/// the other side was saving). Each tap is its own defaults key (`keyPrefix` + id): an
/// append is one `set`, a removal one `removeObject`, each atomic in the defaults
/// daemon, so neither side can overwrite the other's tap.
public struct WidgetActionQueue {
    /// The list format of the first build (never shipped); still read and drained.
    static let legacyKey = "widget_pending_actions"
    static let keyPrefix = "widget_action."
    /// A runaway queue (the app never opened for months) keeps only the newest.
    public static let maxPending = 200

    private let defaults: UserDefaults?

    /// nil = the app group; tests pass their own suite.
    public init(defaults: UserDefaults? = nil) { self.defaults = defaults }

    /// Every pending tap, oldest first. An entry that can't be read (damaged, or a kind
    /// this build doesn't know) is dropped here: it could never be written, and would
    /// otherwise sit in the App Group for good.
    public func pending() -> [WidgetAction] {
        guard let d = WidgetSnapshotStore.shared(defaults) else { return [] }
        let decoder = JSONDecoder()
        var actions = legacy(d, decoder)
        var unreadable: [String] = []
        for (key, value) in d.dictionaryRepresentation() where key.hasPrefix(Self.keyPrefix) {
            if let data = value as? Data, let action = try? decoder.decode(WidgetAction.self, from: data) {
                actions.append(action)
            } else {
                unreadable.append(key)
            }
        }
        for key in unreadable { d.removeObject(forKey: key) }
        return actions.sorted { ($0.at, $0.id) < ($1.at, $1.id) }
    }

    public func append(_ action: WidgetAction) {
        guard let d = WidgetSnapshotStore.shared(defaults),
              let data = try? JSONEncoder().encode(action) else { return }
        d.set(data, forKey: Self.keyPrefix + action.id)
        let all = pending()
        if all.count > Self.maxPending {
            remove(ids: Set(all.prefix(all.count - Self.maxPending).map(\.id)))
        }
    }

    /// Drops the actions the app has written into its stores.
    public func remove(ids: Set<String>) {
        guard !ids.isEmpty, let d = WidgetSnapshotStore.shared(defaults) else { return }
        for id in ids { d.removeObject(forKey: Self.keyPrefix + id) }
        // Remembered, so a Watch tap delivered again isn't written twice (§25 Watch).
        WidgetActionLedger(defaults: defaults).record(ids)
        let old = legacy(d, JSONDecoder())
        if old.contains(where: { ids.contains($0.id) }) {
            let kept = old.filter { !ids.contains($0.id) }
            if kept.isEmpty {
                d.removeObject(forKey: Self.legacyKey)
            } else if let data = try? JSONEncoder().encode(kept) {
                d.set(data, forKey: Self.legacyKey)
            }
        }
    }

    public func clear() {
        guard let d = WidgetSnapshotStore.shared(defaults) else { return }
        d.removeObject(forKey: Self.legacyKey)
        for key in d.dictionaryRepresentation().keys where key.hasPrefix(Self.keyPrefix) {
            d.removeObject(forKey: key)
        }
    }

    private func legacy(_ d: UserDefaults, _ decoder: JSONDecoder) -> [WidgetAction] {
        guard let data = d.data(forKey: Self.legacyKey) else { return [] }
        return (try? decoder.decode([WidgetAction].self, from: data)) ?? []
    }

    /// `snapshot` with the pending taps shown: today's glasses counted, events
    /// marked done gone from "next up".
    public func apply(to snapshot: WidgetSnapshot, at now: Date, calendar: Calendar = .wellnessGregorian) -> WidgetSnapshot {
        Self.apply(pending(), to: snapshot, at: now, calendar: calendar)
    }

    public static func apply(
        _ actions: [WidgetAction], to snapshot: WidgetSnapshot, at now: Date,
        calendar: Calendar = .wellnessGregorian
    ) -> WidgetSnapshot {
        guard !actions.isEmpty else { return snapshot }
        var copy = snapshot
        let today = LocalDate(now, calendar: calendar)
        let glasses = actions.filter { $0.kind == .addWater && $0.day == today }.count
        if glasses > 0, let current = copy.waterGlasses {
            copy.waterGlasses = min(current + glasses, WaterDay.maxGlasses)
        }
        var done = Set<String>()
        for action in actions {
            if case .markDone(let eventId) = action.kind {
                done.insert(WidgetEventKey(eventId: eventId, day: action.day).widgetEventId)
            }
        }
        if !done.isEmpty { copy.nextEvents.removeAll { done.contains($0.id) } }
        // Start / stop taps in order, on top of the fast the app last saw.
        if var fasting = copy.fasting {
            for action in actions {
                switch action.kind {
                case .startFast(let minutes) where fasting.active == nil:
                    fasting.active = WidgetFasting.Active(startedAt: action.at, targetMinutes: minutes)
                case .stopFast:
                    fasting.active = nil
                default:
                    break
                }
            }
            copy.fasting = fasting
        }
        // Favourite meals logged today, on top of a snapshot written before the tap (one
        // written after it already counts the meal: the app logged it).
        for action in actions where action.day == today && action.at > snapshot.updatedAt {
            guard case .logMeal(_, let kcal, let protein, let carbs, let fat) = action.kind else { continue }
            copy.todayKcal += kcal
            copy.todayProtein += protein
            copy.todayCarbs += carbs
            copy.todayFat += fat
        }
        return copy
    }
}

/// Which buttons a widget shows (H6), from what it is showing.
public struct WidgetQuickActions: Equatable, Sendable {
    /// "+1 glass": water tracking is on and today isn't at the cap.
    public var addWater: Bool
    /// "Weigh in": the weight area is shown (opens the app's weigh-in).
    public var weighIn: Bool
    /// "Mark done": the next scheduled item, if it is today.
    public var markDoneEventId: String?

    public static let none = WidgetQuickActions(addWater: false, weighIn: false, markDoneEventId: nil)

    public init(addWater: Bool, weighIn: Bool, markDoneEventId: String?) {
        self.addWater = addWater
        self.weighIn = weighIn
        self.markDoneEventId = markDoneEventId
    }

    public static func resolve(
        snapshot: WidgetSnapshot?, at now: Date,
        enabled: Bool = WidgetFeatureGate.interactiveButtons(),
        calendar: Calendar = .wellnessGregorian
    ) -> WidgetQuickActions {
        guard enabled, let snapshot else { return .none }
        let today = LocalDate(now, calendar: calendar)
        let next = snapshot.shows(.schedule)
            ? snapshot.nextEvents.first { LocalDate($0.scheduledAt, calendar: calendar) == today }
            : nil
        return WidgetQuickActions(
            addWater: snapshot.showsWater && (snapshot.waterGlasses ?? 0) < WaterDay.maxGlasses,
            weighIn: snapshot.shows(.bodyWeight),
            markDoneEventId: next?.id)
    }
}

// MARK: - H5: configurable widgets

/// The numbers the Today widget shows. Configured per widget (Pro); without Pro
/// every one is shown, as before.
public struct TodayWidgetOptions: Equatable, Sendable {
    public var calories: Bool
    public var macros: Bool
    public var water: Bool

    public init(calories: Bool, macros: Bool, water: Bool) {
        self.calories = calories
        self.macros = macros
        self.water = water
    }

    /// The Today widget as it has always been.
    public static let all = TodayWidgetOptions(calories: true, macros: true, water: true)

    /// What a widget configured with `configured` shows. Locked (no Pro, or the flag
    /// off) → `.all`; nothing picked → `.all` (an empty widget helps nobody).
    public static func resolve(_ configured: TodayWidgetOptions, unlocked: Bool) -> TodayWidgetOptions {
        guard unlocked, configured.calories || configured.macros || configured.water else { return .all }
        return configured
    }
}

/// One number the "My stats" widget can show.
public enum WidgetStat: String, CaseIterable, Codable, Sendable {
    case calories, protein, carbs, fat, water, streak, weekWorkouts, weekMeals, weekSleep

    /// At most this many per widget, in every size.
    public static let maxPicks = 4
    /// A new "My stats" widget before the user picks anything.
    public static let defaultPicks: [WidgetStat] = [.calories, .protein, .water, .streak]

    /// The "What to show" area the stat belongs to (L14); nil for water, which has
    /// its own switch.
    public var area: AppArea? {
        switch self {
        case .calories, .protein, .carbs, .fat, .weekMeals: .meals
        case .streak, .weekWorkouts: .workouts
        case .weekSleep: .sleep
        case .water: nil
        }
    }

    /// Whether the stat means anything for this user now: its area is shown, and
    /// water only while water tracking is on.
    public func isAvailable(in snapshot: WidgetSnapshot) -> Bool {
        if self == .water { return snapshot.showsWater }
        return area.map(snapshot.shows) ?? true
    }

    /// The stat's value, its goal where it has one, and progress toward it.
    public func reading(from s: WidgetSnapshot) -> WidgetStatReading {
        func days(_ hit: (WidgetDayStatus) -> Bool) -> Int { s.weekAdherence.filter(hit).count }
        switch self {
        case .calories: return WidgetStatReading(value: Int(s.todayKcal.rounded()), goal: Int(s.kcalGoal.rounded()))
        case .protein: return WidgetStatReading(value: Int(s.todayProtein.rounded()), goal: Int(s.proteinGoal.rounded()))
        case .carbs: return WidgetStatReading(value: Int(s.todayCarbs.rounded()), goal: nil)
        case .fat: return WidgetStatReading(value: Int(s.todayFat.rounded()), goal: nil)
        case .water: return WidgetStatReading(value: s.waterGlasses ?? 0, goal: s.waterGoal)
        case .streak: return WidgetStatReading(value: s.workoutStreak, goal: nil)
        case .weekWorkouts: return WidgetStatReading(value: days(\.workoutDone), goal: 7)
        case .weekMeals: return WidgetStatReading(value: days(\.mealsLogged), goal: 7)
        case .weekSleep: return WidgetStatReading(value: days(\.sleepLogged), goal: 7)
        }
    }
}

public struct WidgetStatReading: Equatable, Sendable {
    public var value: Int
    /// nil or 0 = no goal (no progress bar).
    public var goal: Int?

    public init(value: Int, goal: Int?) {
        self.value = value
        self.goal = goal
    }

    public var progress: Double? {
        guard let goal, goal > 0 else { return nil }
        return min(max(Double(value) / Double(goal), 0), 1)
    }
}

/// The stats a "My stats" widget shows, from the up-to-four slots the user filled.
public enum WidgetStatSelection {
    /// Slots in order, empty ones skipped, repeats dropped, stats that mean nothing
    /// now (a hidden area, water off) left out, at most `WidgetStat.maxPicks`.
    /// Nothing picked, or nothing left → the default picks that are available.
    public static func resolve(_ picks: [WidgetStat?], snapshot: WidgetSnapshot?) -> [WidgetStat] {
        func usable(_ stats: [WidgetStat]) -> [WidgetStat] {
            var seen = Set<WidgetStat>()
            return Array(stats.filter { stat in
                guard seen.insert(stat).inserted else { return false }
                return snapshot.map(stat.isAvailable) ?? true
            }.prefix(WidgetStat.maxPicks))
        }
        let chosen = usable(picks.compactMap { $0 })
        return chosen.isEmpty ? usable(WidgetStat.defaultPicks) : chosen
    }
}

/// What the widget buttons' App Intents do (§25 H6), kept here so it is tested;
/// the intents in `Widgets/WidgetButtons.swift` only call these and reload.
public enum WidgetIntentHandler {
    /// "+1 glass": queues one glass for today. False (nothing queued) while the
    /// buttons are off, water tracking is off, or today is at the cap.
    @discardableResult
    public static func addWater(
        defaults: UserDefaults? = nil,
        at now: Date, enabled: Bool = WidgetFeatureGate.interactiveButtons()
    ) -> Bool {
        let queue = WidgetActionQueue(defaults: defaults)
        let snapshot = WidgetSnapshotStore.loadResolved(at: now, defaults: defaults)
        guard WidgetQuickActions.resolve(snapshot: snapshot, at: now, enabled: enabled).addWater else { return false }
        queue.append(.addWater(at: now))
        return true
    }

    /// "Mark done": queues the occurrence `widgetEventId` as done. False while the
    /// buttons are off, for an id that isn't an event occurrence, or one already queued.
    @discardableResult
    public static func markDone(
        widgetEventId: String, defaults: UserDefaults? = nil,
        at now: Date, enabled: Bool = WidgetFeatureGate.interactiveButtons()
    ) -> Bool {
        let queue = WidgetActionQueue(defaults: defaults)
        guard enabled, let action = WidgetAction.markDone(widgetEventId: widgetEventId, at: now) else { return false }
        guard !queue.pending().contains(where: { $0.kind == action.kind && $0.day == action.day }) else { return false }
        queue.append(action)
        return true
    }

    /// Log a favourite meal (§25, free): queues it with its numbers, so the widget's
    /// calories move at once; the app logs it from the template when next active. False
    /// when the feature is off, meals are hidden or the meal isn't a favourite any more.
    @discardableResult
    public static func logFavoriteMeal(
        id: String, defaults: UserDefaults? = nil, at now: Date,
        enabled: Bool = HomeScreenWidgetGate.enabled()
    ) -> Bool {
        guard enabled,
              let snapshot = WidgetSnapshotStore.loadResolved(at: now, defaults: defaults),
              snapshot.shows(.meals),
              let meal = snapshot.favoriteMeals?.first(where: { $0.id == id })
        else { return false }
        WidgetActionQueue(defaults: defaults).append(WidgetAction(
            kind: .logMeal(templateId: meal.id, kcal: meal.kcal, protein: meal.protein, carbs: meal.carbs, fat: meal.fat),
            day: LocalDate(now, calendar: .wellnessGregorian), at: now))
        return true
    }

    /// The Control Center switch (§25): makes a fast run (`running`) or not. Queues the
    /// start / stop only when it changes something. False when nothing was queued, under
    /// the same rules as `toggleFast`.
    @discardableResult
    public static func setFast(
        running: Bool, defaults: UserDefaults? = nil, at now: Date,
        enabled: Bool = HomeScreenWidgetGate.enabled(),
        subscriptionEnabled: Bool = ReleaseScope.proSubscription,
        flagOn: (ProFeature) -> Bool = { $0.isFlagOn }
    ) -> Bool {
        let current = WidgetSnapshotStore.loadResolved(at: now, defaults: defaults)?.fasting?.active != nil
        guard current != running else { return false }
        return toggleFast(defaults: defaults, at: now, enabled: enabled,
                          subscriptionEnabled: subscriptionEnabled, flagOn: flagOn)
    }

    /// Start / stop fast: stops the running fast, or starts one with the user's last
    /// preset. False while the widgets are off, fasting is off or locked for this
    /// user, or there is no snapshot yet.
    @discardableResult
    public static func toggleFast(
        defaults: UserDefaults? = nil, at now: Date,
        enabled: Bool = HomeScreenWidgetGate.enabled(),
        subscriptionEnabled: Bool = ReleaseScope.proSubscription,
        flagOn: (ProFeature) -> Bool = { $0.isFlagOn }
    ) -> Bool {
        guard enabled,
              HomeScreenWidgetGate.unlocked(
                .fasting, unlocked: WidgetProState.load(defaults: defaults),
                subscriptionEnabled: subscriptionEnabled, flagOn: flagOn),
              let fasting = WidgetSnapshotStore.loadResolved(at: now, defaults: defaults)?.fasting
        else { return false }
        let queue = WidgetActionQueue(defaults: defaults)
        let day = LocalDate(now, calendar: .wellnessGregorian)
        let kind: WidgetAction.Kind = fasting.active == nil
            ? .startFast(targetMinutes: fasting.nextTargetMinutes) : .stopFast
        queue.append(WidgetAction(kind: kind, day: day, at: now))
        return true
    }
}
