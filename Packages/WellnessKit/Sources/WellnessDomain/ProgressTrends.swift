import Foundation
import WellnessModels

// MARK: - Body weight

public struct WeightPoint: Equatable, Sendable {
    public let date: Date
    public let kg: Double
    public init(date: Date, kg: Double) { self.date = date; self.kg = kg }
}

/// Which way the user's goal wants body weight to move.
public enum WeightGoalDirection: Sendable {
    case down, up, hold

    public init(goal: String) {
        switch goal {
        case "fat_loss": self = .down
        case "muscle_gain": self = .up
        default: self = .hold
        }
    }

    /// Whether a change over the period moves toward the goal. For `hold`, staying
    /// within ±`holdToleranceKg` counts as on track.
    public func isOnTrack(changeKg: Double, holdToleranceKg: Double = 1.0) -> Bool {
        switch self {
        case .down: changeKg < 0
        case .up: changeKg > 0
        case .hold: abs(changeKg) <= holdToleranceKg
        }
    }
}

public struct BodyWeightProgress: Equatable, Sendable {
    public let latest: WeightPoint?
    /// Latest minus earliest weigh-in in the period. Needs two entries.
    public let changeKg: Double?
    /// Change per week along the trend. Needs weigh-ins spanning at least a week,
    /// otherwise day-to-day water swings dominate.
    public let weeklyRateKg: Double?
    /// Trailing mean over `trendDays` at each weigh-in — smooths daily noise.
    public let trend: [WeightPoint]

    public static func build(_ entries: [WeightPoint], trendDays: Int = 7) -> BodyWeightProgress {
        let sorted = entries.sorted { $0.date < $1.date }
        guard let first = sorted.first, let last = sorted.last else {
            return BodyWeightProgress(latest: nil, changeKg: nil, weeklyRateKg: nil, trend: [])
        }
        let window = TimeInterval(max(trendDays, 1)) * 86_400
        let trend = sorted.map { point -> WeightPoint in
            let inWindow = sorted.filter { $0.date <= point.date && $0.date > point.date.addingTimeInterval(-window) }
            return WeightPoint(date: point.date, kg: inWindow.map(\.kg).reduce(0, +) / Double(inWindow.count))
        }
        let spanDays = last.date.timeIntervalSince(first.date) / 86_400
        let rate: Double? = {
            guard spanDays >= 7, let t0 = trend.first, let t1 = trend.last else { return nil }
            return (t1.kg - t0.kg) / (spanDays / 7)
        }()
        return BodyWeightProgress(
            latest: last,
            changeKg: sorted.count >= 2 ? last.kg - first.kg : nil,
            weeklyRateKg: rate,
            trend: trend
        )
    }
}

// MARK: - Strength (per lift)

public struct LiftPoint: Equatable, Sendable {
    public let day: Date
    public let topWeightKg: Double
    public let reps: Int
    public let e1rm: Double
}

public struct LiftProgress: Equatable, Sendable {
    public let exerciseId: String
    /// Sessions inside the period that logged a weighted set, oldest first.
    public let points: [LiftPoint]
    /// Best estimated 1RM before the period — the bar a new record has to beat.
    public let bestE1rmBefore: Double?

    public var latest: LiftPoint? { points.last }
    public var bestInPeriod: LiftPoint? { points.max { $0.e1rm < $1.e1rm } }
    /// Top-set weight change across the period (latest − first).
    public var weightChangeKg: Double? {
        guard points.count >= 2, let a = points.first, let b = points.last else { return nil }
        return b.topWeightKg - a.topWeightKg
    }
    public var e1rmChange: Double? {
        guard points.count >= 2, let a = points.first, let b = points.last else { return nil }
        return b.e1rm - a.e1rm
    }
    /// True when the period's best beats everything logged before it. The first
    /// ever session of a lift is a baseline, not a record.
    public var setsNewRecord: Bool {
        guard let best = bestInPeriod?.e1rm else { return false }
        guard let before = bestE1rmBefore else { return points.count >= 2 && best > (points.first?.e1rm ?? best) }
        return best > before
    }
}

public enum LiftProgressBuilder {
    /// Exercises with at least one weighted set in `period`, most-trained first
    /// (ties by id, so the default selection is stable).
    public static func trainedLifts(_ sessions: [WorkoutSession], in period: DateInterval) -> [String] {
        var counts: [String: Int] = [:]
        for s in sessions where s.endedAt != nil && contains(period, s.startedAt) {
            for id in Set(s.sets.filter { $0.weight != nil && $0.reps > 0 }.map(\.exerciseId)) {
                counts[id, default: 0] += 1
            }
        }
        return counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key)
    }

    /// `allSessions` should be the full history, so the record baseline is real.
    public static func build(
        exerciseId: String, allSessions: [WorkoutSession], period: DateInterval
    ) -> LiftProgress {
        let history = buildExerciseProgress(WorkoutHistory.trainingSessions(from: allSessions))[exerciseId]
        var inPeriod: [LiftPoint] = []
        var bestBefore: Double?
        for s in history?.sessions ?? [] {
            guard let w = s.topWeightKg, let e = s.e1rm else { continue }
            if s.day < period.start {
                bestBefore = max(bestBefore ?? e, e)
            } else if contains(period, s.day) {
                inPeriod.append(LiftPoint(day: s.day, topWeightKg: w, reps: s.repsAtTopWeight, e1rm: e))
            }
        }
        return LiftProgress(exerciseId: exerciseId, points: inPeriod, bestE1rmBefore: bestBefore)
    }

    private static func contains(_ period: DateInterval, _ date: Date) -> Bool {
        date >= period.start && date < period.end
    }
}
