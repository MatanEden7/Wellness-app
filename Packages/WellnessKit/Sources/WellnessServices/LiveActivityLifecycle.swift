import Foundation

/// The ActivityKit-free part of `LiveActivityController`: which activity to update,
/// which to end and whether to start one, and what each content state's stale moment
/// and on-screen phase are. Pure, so it's tested on the Mac.
public enum LiveActivityLifecycle {
    /// An activity as ActivityKit reports it.
    public enum Phase: Sendable, Equatable {
        /// `.active` (or `.pending`): on screen and updatable.
        case live
        /// `.stale`: past its stale date, still on screen and updatable.
        case stale
        /// `.ended` / `.dismissed`: ended by us or by the system (its ~8-hour cap), maybe
        /// still on the Lock Screen. Can't be updated.
        case ended
    }

    public struct Existing: Equatable, Sendable {
        public var id: String
        /// What identifies the thing it shows: the session's / fast's start.
        public var key: Date
        public var phase: Phase
        public init(id: String, key: Date, phase: Phase) { self.id = id; self.key = key; self.phase = phase }
    }

    public struct Plan: Equatable, Sendable {
        /// Update this one in place.
        public var update: String?
        /// End these now (`.immediate`): leftovers from another session / fast, duplicates,
        /// and ended ones still on the Lock Screen.
        public var end: [String]
        /// Start a new one (only when none is live for `want`).
        public var request: Bool
        public init(update: String? = nil, end: [String] = [], request: Bool = false) {
            self.update = update; self.end = end; self.request = request
        }
    }

    /// Reconciles what exists with what should (`want`: the key to show, nil = none).
    /// - one live / stale activity for `want` is kept and updated; any second is ended;
    /// - an ended one for `want` (the system's time cap, a reboot) is cleared and a new
    ///   one started, so a 16-hour fast doesn't silently lose its activity at hour 8;
    /// - everything else ends, so nothing outlives its session, fast or night.
    public static func plan(existing: [Existing], want: Date?) -> Plan {
        var plan = Plan()
        for activity in existing {
            if plan.update == nil, activity.phase != .ended, activity.key == want {
                plan.update = activity.id
            } else {
                plan.end.append(activity.id)
            }
        }
        plan.request = want != nil && plan.update == nil
        return plan
    }

    // MARK: Stale moments

    /// A workout's content goes stale when its rest ends (the countdown turns into "Rest
    /// over") or, between sets, after `workoutIdle` without an update — a killed app or
    /// a forgotten session then says "open the app" instead of "working" for hours.
    public static let workoutIdle: TimeInterval = 3600

    public static func workoutStaleDate(restEnd: Date?, now: Date) -> Date {
        if let restEnd, restEnd > now { return restEnd }
        return now.addingTimeInterval(workoutIdle)
    }

    /// A fast goes stale at its goal: the system redraws it then, so it says "Goal
    /// reached" while the clock keeps counting until the fast is stopped.
    public static func fastStaleDate(targetEnd: Date) -> Date { targetEnd }
}

/// What a rest / workout Live Activity shows, from its state and the system's `isStale`.
public enum WorkoutActivityPhase: Equatable, Sendable {
    /// A rest counting down to `end`.
    case resting(ClosedRange<Date>)
    /// The rest ran out (stale at its end, before the app updated).
    case restOver
    /// Between sets.
    case working
    /// No update for `workoutIdle`: the app was killed or the session forgotten.
    case idle

    public static func phase(restEnd: Date?, isStale: Bool, now: Date) -> WorkoutActivityPhase {
        if let restEnd {
            // `Text(timerInterval:)` traps on an inverted range: an ended rest never builds one.
            return restEnd > now && !isStale ? .resting(now...restEnd) : .restOver
        }
        return isStale ? .idle : .working
    }
}

/// What the fasting Live Activity says under its clock.
public enum FastActivityPhase: Equatable, Sendable {
    case toGoal
    case goalReached

    public static func phase(targetEnd: Date, isStale: Bool, now: Date) -> FastActivityPhase {
        isStale || now >= targetEnd ? .goalReached : .toGoal
    }

    /// The ring's range: start to goal, at least a minute (a zero-length range traps).
    public static func ring(start: Date, targetEnd: Date) -> ClosedRange<Date> {
        start...max(targetEnd, start.addingTimeInterval(60))
    }
}
