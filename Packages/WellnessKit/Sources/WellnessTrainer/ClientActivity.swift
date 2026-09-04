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

    /// Adherence counts only assigned work. Off-plan activity deliberately does
    /// NOT inflate it: a client inventing their own training is not the same as
    /// following the plan, however commendable.
    public var adherence: Adherence {
        let assigned = items.filter {
            $0.status == .completed || $0.status == .missed
        }
        return Adherence(
            assigned: assigned.count,
            completed: assigned.filter { $0.status == .completed }.count,
            daysSinceLastLog: daysSinceLastLog
        )
    }

    /// Counted from anything the trainee actually did, on-plan or not — someone
    /// training off-plan every day has not disengaged.
    public var daysSinceLastLog: Int {
        let logged = items.filter { $0.status == .completed || $0.status == .offPlan }
        guard let latest = logged.map(\.date).max() else { return .max }
        return max(0, Calendar(identifier: .gregorian)
            .dateComponents([.day], from: latest, to: .now).day ?? 0)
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
