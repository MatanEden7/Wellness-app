import Foundation
import WellnessModels

/// How Apple Health data joins what the user logs in the app, without counting
/// anything twice:
/// - Anything this app wrote to Health is ignored on the way back in.
/// - The user's own entry wins: a Health night overlapping a logged night, a
///   Health weigh-in on a day with a logged one, or a Health workout overlapping
///   a logged session is dropped.
public enum HealthMerge {
    /// Asleep samples less than this far apart belong to the same night (the Watch
    /// splits a night into stages with short awake gaps between them).
    public static let nightGap: TimeInterval = 2 * 3600
    /// Shorter stretches (a doze on the couch) don't count as a night.
    public static let minimumNight: TimeInterval = 3600

    // MARK: Sleep

    /// Groups asleep samples into nights. Overlapping samples from several sources
    /// (iPhone and Watch) collapse into one span.
    public static func nights(from samples: [HealthSleepSample]) -> [SleepEntry] {
        let sorted = samples.filter { !$0.isFromThisApp && $0.end > $0.start }.sorted { $0.start < $1.start }
        var groups: [(start: Date, end: Date)] = []
        for s in sorted {
            if let last = groups.last, s.start.timeIntervalSince(last.end) <= nightGap {
                groups[groups.count - 1].end = max(last.end, s.end)
            } else {
                groups.append((s.start, s.end))
            }
        }
        return groups
            .filter { $0.end.timeIntervalSince($0.start) >= minimumNight }
            .map { g in
                SleepEntry(
                    id: "\(HealthImport.idPrefix)sleep:\(Int(g.start.timeIntervalSince1970))",
                    startedAt: g.start, endedAt: g.end)
            }
    }

    /// Logged nights plus the Health nights that don't overlap one, newest first.
    public static func sleep(logged: [SleepEntry], imported: [SleepEntry]) -> [SleepEntry] {
        let extra = imported.filter { night in
            !logged.contains { overlaps(night.startedAt, night.endedAt, $0.startedAt, $0.endedAt) }
        }
        return (logged + extra).sorted { $0.startedAt > $1.startedAt }
    }

    // MARK: Weight

    /// Health weigh-ins as entries, minus the ones this app wrote.
    public static func weighIns(from samples: [HealthWeightSample]) -> [BodyWeightEntry] {
        samples.filter { !$0.isFromThisApp && BodyWeightEntry.validRangeKg.contains($0.kg) }
            .map { BodyWeightEntry(id: HealthImport.idPrefix + $0.id, recordedAt: $0.date, kg: $0.kg) }
    }

    /// Logged weigh-ins plus Health ones on days with no logged weigh-in, newest first.
    public static func weighIns(
        logged: [BodyWeightEntry], imported: [BodyWeightEntry], calendar: Calendar = .current
    ) -> [BodyWeightEntry] {
        let loggedDays = Set(logged.map { calendar.startOfDay(for: $0.recordedAt) })
        let extra = imported.filter { !loggedDays.contains(calendar.startOfDay(for: $0.recordedAt)) }
        return (logged + extra).sorted { $0.recordedAt > $1.recordedAt }
    }

    // MARK: Workouts

    /// Health workouts worth showing next to the app's sessions: not written by
    /// this app, and not the same workout recorded twice (a Watch workout running
    /// while the session was logged here). Newest first.
    public static func workouts(_ health: [HealthWorkout], excluding sessions: [WorkoutSession]) -> [HealthWorkout] {
        health.filter { w in
            !w.isFromThisApp && matchingSession(for: w, in: sessions) == nil
        }
        .sorted { $0.start > $1.start }
    }

    /// The logged session that is the same workout as `workout`: they overlap for at
    /// least half of the shorter one.
    public static func matchingSession(for workout: HealthWorkout, in sessions: [WorkoutSession]) -> WorkoutSession? {
        sessions.first { s in
            guard let end = s.endedAt else { return false }
            let overlap = min(end, workout.end).timeIntervalSince(max(s.startedAt, workout.start))
            let shorter = min(end.timeIntervalSince(s.startedAt), workout.duration)
            return shorter > 0 && overlap >= shorter / 2
        }
    }

    /// The Watch's recording of a logged session, for its calories and heart rate.
    public static func watchRecording(of session: WorkoutSession, in health: [HealthWorkout]) -> HealthWorkout? {
        health.first { !$0.isFromThisApp && matchingSession(for: $0, in: [session]) != nil }
    }

    private static func overlaps(_ aStart: Date, _ aEnd: Date?, _ bStart: Date, _ bEnd: Date?) -> Bool {
        let aE = aEnd ?? .distantFuture, bE = bEnd ?? .distantFuture
        return aStart < bE && bStart < aE
    }
}
