import Foundation
import WellnessModels

/// Aggregates for the Workouts screen summary (count vs time metric, day vs week
/// timeframe) and the history / per-exercise progression views.
public struct WorkoutPeriodSummary: Equatable, Sendable {
    public var sessionCount: Int
    public var totalSets: Int
    public var totalVolumeKg: Double
    public var totalSeconds: Int

    public static let empty = WorkoutPeriodSummary(sessionCount: 0, totalSets: 0, totalVolumeKg: 0, totalSeconds: 0)
}

public enum WorkoutHistory: Sendable {

    /// Sunday-first week containing `date`, independent of the device locale's
    /// first weekday (the app-wide convention, ALN-1).
    public static func weekInterval(containing date: Date, calendar: Calendar = .current) -> DateInterval {
        var cal = calendar
        cal.firstWeekday = 1
        let day = cal.startOfDay(for: date)
        let weekday = cal.component(.weekday, from: day)
        let start = cal.date(byAdding: .day, value: -(weekday - 1), to: day) ?? day
        let end = cal.date(byAdding: .day, value: 7, to: start) ?? start
        return DateInterval(start: start, end: end)
    }

    public static func dayInterval(containing date: Date, calendar: Calendar = .current) -> DateInterval {
        let start = calendar.startOfDay(for: date)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        return DateInterval(start: start, end: end)
    }

    /// Half-open: a session that starts exactly at `interval.end` is excluded.
    public static func summarize(
        _ sessions: [WorkoutSession],
        in interval: DateInterval,
        weightIsKg: (String) -> Bool = { _ in true }
    ) -> WorkoutPeriodSummary {
        var out = WorkoutPeriodSummary.empty
        for s in sessions where s.startedAt >= interval.start && s.startedAt < interval.end {
            out.sessionCount += 1
            out.totalSets += s.sets.count
            for set in s.sets {
                if let w = set.weight, weightIsKg(set.exerciseId) { out.totalVolumeKg += w * Double(set.reps) }
            }
            if let d = s.duration { out.totalSeconds += Int(d) }
        }
        return out
    }

    /// Finished sessions only, converted for `buildExerciseProgress`. Sets without a
    /// positive rep count are dropped.
    public static func trainingSessions(from sessions: [WorkoutSession]) -> [TrainingSession] {
        sessions.compactMap { s in
            guard let end = s.endedAt else { return nil }
            return TrainingSession(
                id: s.id,
                startedAt: s.startedAt,
                duration: end.timeIntervalSince(s.startedAt),
                sets: s.sets.filter { $0.reps > 0 }.map {
                    TrainingSet(exerciseId: $0.exerciseId, reps: $0.reps, weightKg: $0.weight)
                }
            )
        }
    }

    public struct ExerciseSummary: Equatable, Sendable {
        public var exerciseId: String
        public var sessionCount: Int
        public var bestE1rm: Double?
        public var bestSetWeightKg: Double?
        public var bestSetReps: Int
        public var isPersonalBest: Bool
    }

    /// Per-exercise progression, most-trained first (ties by id, deterministic).
    public static func exerciseSummaries(from sessions: [WorkoutSession]) -> [ExerciseSummary] {
        let progress = buildExerciseProgress(trainingSessions(from: sessions))
        let plateaus = Dictionary(
            detectPlateaus(progress, minSessions: 1).map { ($0.exerciseId, $0) },
            uniquingKeysWith: { a, _ in a }
        )
        return progress.values.map { p in
            let best = p.sessions.max { ($0.e1rm ?? 0) < ($1.e1rm ?? 0) }
            return ExerciseSummary(
                exerciseId: p.exerciseId,
                sessionCount: p.sessionCount,
                bestE1rm: p.bestE1rm,
                bestSetWeightKg: best?.topWeightKg,
                bestSetReps: best?.repsAtTopWeight ?? 0,
                isPersonalBest: plateaus[p.exerciseId]?.isPersonalBest ?? false
            )
        }.sorted {
            $0.sessionCount != $1.sessionCount ? $0.sessionCount > $1.sessionCount : $0.exerciseId < $1.exerciseId
        }
    }
}
