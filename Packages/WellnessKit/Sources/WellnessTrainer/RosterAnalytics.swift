import Foundation

/// What the roster tells a trainer to do about a client. §8.
///
/// The product insight is that adherence and response are *separate* signals and
/// must never be blended into one score: a client who follows the plan and
/// stalls needs a different plan, while one who doesn't follow it needs a
/// conversation. A single number cannot tell you which.
public enum RosterVerdict: String, Sendable, Codable, CaseIterable {
    /// Doing the work, and it's working.
    case onTrack
    /// Doing the work, and it isn't working — the plan needs changing.
    case planNeedsChanging
    /// Not doing the work.
    case notFollowing
    /// Engagement is falling away.
    case disengaging
}

/// Are they doing the work?
public struct Adherence: Sendable, Hashable, Codable {
    public let assigned: Int
    public let completed: Int
    /// Days since anything at all was logged.
    public let daysSinceLastLog: Int

    public init(assigned: Int, completed: Int, daysSinceLastLog: Int) {
        self.assigned = assigned
        self.completed = completed
        self.daysSinceLastLog = daysSinceLastLog
    }

    /// 0...1. An empty plan is vacuously perfect rather than zero — a client
    /// with nothing assigned has not failed to do anything.
    public var rate: Double {
        assigned == 0 ? 1.0 : Double(completed) / Double(assigned)
    }
}

/// Is the body responding?
public struct GoalResponse: Sendable, Hashable, Codable {
    /// Change in the goal metric over the window, in its own units.
    public let delta: Double
    /// The direction that counts as progress: -1 losing, +1 gaining, 0 maintain.
    public let desiredDirection: Double
    /// Movement smaller than this counts as flat.
    public let noiseThreshold: Double

    public init(delta: Double, desiredDirection: Double, noiseThreshold: Double) {
        self.delta = delta
        self.desiredDirection = desiredDirection
        self.noiseThreshold = noiseThreshold
    }

    public var isImproving: Bool {
        if desiredDirection == 0 { return abs(delta) <= noiseThreshold }
        return delta * desiredDirection > noiseThreshold
    }

    public var isFlat: Bool {
        desiredDirection == 0 ? false : abs(delta) <= noiseThreshold
    }

    public var isWorsening: Bool {
        if desiredDirection == 0 { return abs(delta) > noiseThreshold }
        return delta * desiredDirection < -noiseThreshold
    }
}

public struct RosterEntry: Sendable, Hashable, Codable {
    public let traineeId: String
    public let displayName: String
    public let adherence: Adherence
    public let response: GoalResponse
    public let weeksCoached: Int

    public init(
        traineeId: String, displayName: String,
        adherence: Adherence, response: GoalResponse, weeksCoached: Int
    ) {
        self.traineeId = traineeId; self.displayName = displayName
        self.adherence = adherence; self.response = response
        self.weeksCoached = weeksCoached
    }

    public var verdict: RosterVerdict { RosterAnalytics.verdict(for: self) }
}

public enum RosterAnalytics {
    /// Below this, a client is not meaningfully following the plan.
    public static let adherenceFloor = 0.6
    /// No logging for this long reads as disengagement regardless of the rest.
    public static let disengagementDays = 7

    public static func verdict(for entry: RosterEntry) -> RosterVerdict {
        // Disengagement is checked first and overrides everything: a client who
        // stopped logging a week ago has no meaningful adherence or response
        // figure, whatever the arithmetic says.
        if entry.adherence.daysSinceLastLog >= disengagementDays {
            return .disengaging
        }
        guard entry.adherence.rate >= adherenceFloor else {
            return .notFollowing
        }
        return entry.response.isImproving ? .onTrack : .planNeedsChanging
    }

    /// Roster order: the people who need attention, first. Within a verdict,
    /// worse adherence sorts higher.
    public static func triageOrder(_ entries: [RosterEntry]) -> [RosterEntry] {
        let priority: [RosterVerdict: Int] = [
            .disengaging: 0, .notFollowing: 1, .planNeedsChanging: 2, .onTrack: 3,
        ]
        return entries.sorted { a, b in
            let pa = priority[a.verdict] ?? 9
            let pb = priority[b.verdict] ?? 9
            if pa != pb { return pa < pb }
            if a.adherence.rate != b.adherence.rate {
                return a.adherence.rate < b.adherence.rate
            }
            return a.displayName < b.displayName
        }
    }

    public static func needingAttention(_ entries: [RosterEntry]) -> [RosterEntry] {
        entries.filter { $0.verdict != .onTrack }
    }
}

// MARK: - Day bucketing

/// Adherence day boundaries use the *trainee's* timezone, never the trainer's
/// and never UTC — otherwise a client in another timezone shows phantom missed
/// days. Same rule as `deliverAt` composition in §6.2.
public enum AdherenceCalendar {
    public static func dayStart(for date: Date, timeZone: TimeZone) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        return cal.startOfDay(for: date)
    }

    public static func daysBetween(_ from: Date, _ to: Date, timeZone: TimeZone) -> Int {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let a = cal.startOfDay(for: from)
        let b = cal.startOfDay(for: to)
        return cal.dateComponents([.day], from: a, to: b).day ?? 0
    }

    public static func sameDay(_ a: Date, _ b: Date, timeZone: TimeZone) -> Bool {
        daysBetween(a, b, timeZone: timeZone) == 0
    }
}
