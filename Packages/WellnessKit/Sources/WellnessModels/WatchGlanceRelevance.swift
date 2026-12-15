import Foundation

/// How much each Watch glance matters right now, for the Smart Stack: watchOS lifts the
/// highest-scored widget to the top. Pure, so it's tested on the Mac; the Watch widget
/// extension only copies the score into its timeline entry.
public enum WatchGlanceTopic: String, CaseIterable, Sendable {
    case calories, water, fast, nextWorkout
}

extension WatchGlance {
    /// Lead time before a planned workout when its glance rises.
    public static let workoutLead: TimeInterval = 2 * 3600
    /// The last stretch of a fast, when its glance rises again.
    public static let fastFinalStretch: TimeInterval = 3600

    /// 0 (nothing to show) to 100 (look now). Ordered so a fast near its goal or a
    /// workout about to start beats the always-there calories and water.
    public func relevance(of topic: WatchGlanceTopic, at now: Date) -> Float {
        // Old day totals sink; a fast or a workout is a fixed time and stays right overnight.
        switch topic {
        case .calories:
            if isStale(at: now) { return 0 }
            return kcalGoal > 0 && kcal < kcalGoal ? 20 : 10
        case .water:
            guard let water, !isStale(at: now) else { return 0 }
            guard let goal = waterGoal, goal > 0 else { return 10 }
            return water < goal ? 30 : 5
        case .fast:
            guard fastStartedAt != nil else { return 0 }
            guard let end = fastTargetEnd else { return 60 }
            if now >= end { return 100 }
            return end.timeIntervalSince(now) <= Self.fastFinalStretch ? 90 : 60
        case .nextWorkout:
            guard let at = nextWorkoutAt else { return 0 }
            if now >= at { return 0 }
            return at.timeIntervalSince(now) <= Self.workoutLead ? 80 : 15
        }
    }

    /// The moments a score changes and the timeline needs an entry: the start of a fast's
    /// final hour, its goal, a workout's lead time. Only the future ones.
    public func relevanceDates(after now: Date) -> [Date] {
        var dates: [Date] = []
        if let end = fastTargetEnd {
            dates += [end.addingTimeInterval(-Self.fastFinalStretch), end]
        }
        if let at = nextWorkoutAt { dates.append(at.addingTimeInterval(-Self.workoutLead)) }
        return Array(Set(dates.filter { $0 > now })).sorted()
    }
}

// MARK: - Which complications to reload

extension WatchGlanceTopic {
    /// The complication kind in the Watch widget extension ("Watch.calories" …).
    public var widgetKind: String { "Watch.\(rawValue)" }

    /// The complication a Watch tap changes on screen (`WatchGlance.applying`).
    public init(after kind: WatchAction.Kind) {
        switch kind {
        case .addWater: self = .water
        case .startFast, .stopFast: self = .fast
        case .logMeal: self = .calories
        }
    }
}

extension WatchGlance {
    /// The complications whose face changes when `new` replaces `old` (both as shown, taps
    /// laid on): their own values, a new language, or the day totals' stale moment moving
    /// by an hour or more. Nothing changed: nothing to reload.
    public static func changedTopics(old: WatchGlance?, new: WatchGlance?) -> Set<WatchGlanceTopic> {
        guard let old, let new else { return old == nil && new == nil ? [] : Set(WatchGlanceTopic.allCases) }
        if old.language != new.language { return Set(WatchGlanceTopic.allCases) }
        var out = Set<WatchGlanceTopic>()
        if old.kcal != new.kcal || old.kcalGoal != new.kcalGoal { out.insert(.calories) }
        if old.water != new.water || old.waterGoal != new.waterGoal { out.insert(.water) }
        if old.fastStartedAt != new.fastStartedAt || old.fastTargetMinutes != new.fastTargetMinutes {
            out.insert(.fast)
        }
        if old.nextWorkoutTitle != new.nextWorkoutTitle || old.nextWorkoutAt != new.nextWorkoutAt {
            out.insert(.nextWorkout)
        }
        if abs(new.updatedAt.timeIntervalSince(old.updatedAt)) >= 3600 { out.formUnion([.calories, .water]) }
        return out
    }
}
