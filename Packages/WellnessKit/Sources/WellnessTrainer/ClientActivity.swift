import Foundation

/// What kind of thing happened.
public enum ActivityKind: String, Sendable, Codable, CaseIterable {
    case workout
    case meal
    case sleep
    case bodyWeight
}

/// How an item stands relative to the plan.
///
/// The `offPlan` case is the one a coach actually needs and that a plain
/// adherence percentage hides: a client at 60% who is also training twice a week
/// on their own is a completely different conversation from one who is simply
/// doing nothing.
public enum ActivityStatus: String, Sendable, Codable {
    /// Assigned by the coach, and done.
    case completed
    /// Assigned by the coach, and not done.
    case missed
    /// Assigned by the coach, still ahead.
    case upcoming
    /// The trainee did this themselves — it was never in the plan.
    case offPlan
}

public struct ClientActivityItem: Sendable, Hashable, Codable, Identifiable {
    public let id: String
    public let date: Date
    public let kind: ActivityKind
    public let title: String
    public let status: ActivityStatus
    /// Free-text detail — "3×8 @ 60kg", "620 kcal".
    public let detail: String?

    public init(
        id: String, date: Date, kind: ActivityKind, title: String,
        status: ActivityStatus, detail: String? = nil
    ) {
        self.id = id; self.date = date; self.kind = kind
        self.title = title; self.status = status; self.detail = detail
    }

    /// True when the trainee authored it rather than the coach (D34 `origin`).
    public var isTraineeAuthored: Bool { status == .offPlan }
}

/// A client's recent history, sliced the way a coach reads it.
public struct ClientActivity: Sendable {
    public let items: [ClientActivityItem]

    public init(items: [ClientActivityItem]) {
        self.items = items
    }

    /// Assigned and not done. Most recent first — the coach cares about last
    /// week far more than last month.
    public var missed: [ClientActivityItem] {
        items.filter { $0.status == .missed }.sorted { $0.date > $1.date }
    }

    /// Things the trainee did that the coach never planned.
    public var offPlan: [ClientActivityItem] {
        items.filter { $0.status == .offPlan }.sorted { $0.date > $1.date }
    }

    public var completed: [ClientActivityItem] {
        items.filter { $0.status == .completed }.sorted { $0.date > $1.date }
    }

    /// Still ahead of them — the plan as it currently stands.
    public var upcoming: [ClientActivityItem] {
        items.filter { $0.status == .upcoming }.sorted { $0.date < $1.date }
    }

    /// Kinds a coach *assigns* and can therefore be missed. A weigh-in is a
    /// measurement the trainee takes, never a pass/fail task, so it is not
    /// adherence (§8) — counting it inflated the rate, since a weigh-in is
    /// never "missed".
    static let adherenceKinds: Set<ActivityKind> = [.workout, .meal, .sleep]

    /// Assigned work only, and only the kinds in `adherenceKinds`. Off-plan
    /// activity deliberately does NOT inflate it: a client inventing their own
    /// training is not the same as following the plan, however commendable.
    public func adherence(now: Date = .now, timeZone: TimeZone = .current) -> Adherence {
        let assigned = items.filter {
            Self.adherenceKinds.contains($0.kind)
                && ($0.status == .completed || $0.status == .missed)
        }
        return Adherence(
            assigned: assigned.count,
            completed: assigned.filter { $0.status == .completed }.count,
            daysSinceLastLog: daysSinceLastLog(now: now, timeZone: timeZone)
        )
    }

    /// Calendar days (in the trainee's time zone) since anything was logged,
    /// on-plan or not — someone training off-plan every day has not
    /// disengaged. Measured against the caller's `now`, in whole calendar days
    /// rather than 24-hour periods, so it cannot flip with the time of day.
    public func daysSinceLastLog(now: Date = .now, timeZone: TimeZone = .current) -> Int {
        let logged = items.filter { $0.status == .completed || $0.status == .offPlan }
        guard let latest = logged.map(\.date).max() else { return .max }
        return max(0, AdherenceCalendar.daysBetween(latest, now, timeZone: timeZone))
    }

    /// §8: adherence split per kind (workouts / meals / sleep) over the two
    /// standard windows, never one blended lifetime number.
    public func adherenceByKind(
        now: Date = .now, timeZone: TimeZone = .current
    ) -> [KindAdherence] {
        [ActivityKind.workout, .meal, .sleep].map { kind in
            KindAdherence(
                kind: kind,
                sevenDay: windowedAdherence(kind: kind, days: 7, now: now, timeZone: timeZone),
                twentyEightDay: windowedAdherence(kind: kind, days: 28, now: now, timeZone: timeZone)
            )
        }
    }

    private func windowedAdherence(
        kind: ActivityKind, days: Int, now: Date, timeZone: TimeZone
    ) -> Adherence {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let today = cal.startOfDay(for: now)
        let start = cal.date(byAdding: .day, value: -(days - 1), to: today)!
        let end = cal.date(byAdding: .day, value: 1, to: today)!
        // Half-open [start, end): a midnight item belongs to the day it starts.
        let scoped = items.filter {
            $0.kind == kind && $0.date >= start && $0.date < end
                && ($0.status == .completed || $0.status == .missed)
        }
        return Adherence(
            assigned: scoped.count,
            completed: scoped.filter { $0.status == .completed }.count,
            daysSinceLastLog: daysSinceLastLog(now: now, timeZone: timeZone)
        )
    }

    /// Missed items grouped by what kind they were, so a coach can see at a
    /// glance whether the problem is training or eating.
    public func missedCounts() -> [ActivityKind: Int] {
        Dictionary(grouping: missed, by: \.kind).mapValues(\.count)
    }

    public func items(on day: Date, timeZone: TimeZone = .current) -> [ClientActivityItem] {
        items.filter { AdherenceCalendar.sameDay($0.date, day, timeZone: timeZone) }
    }
}

/// One kind's adherence over the two windows §8 specifies.
public struct KindAdherence: Sendable, Hashable {
    public let kind: ActivityKind
    public let sevenDay: Adherence
    public let twentyEightDay: Adherence

    public init(kind: ActivityKind, sevenDay: Adherence, twentyEightDay: Adherence) {
        self.kind = kind; self.sevenDay = sevenDay; self.twentyEightDay = twentyEightDay
    }
}
