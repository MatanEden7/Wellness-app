import Foundation
import WellnessModels

/// What a finished workout achieved, for the finish screen: the work done and the
/// exercises where the user beat every earlier session.
public struct SessionRecap: Equatable, Sendable {
    public let totalSets: Int
    /// Reps × weight over every weighted set, in kg.
    public let volumeKg: Double
    /// Exercises (in the order first done) whose best set this session — by
    /// estimated one-rep max — beats every earlier finished session's. A first
    /// time on an exercise is not a record.
    public let personalBests: [String]

    public init(totalSets: Int, volumeKg: Double, personalBests: [String]) {
        self.totalSets = totalSets
        self.volumeKg = volumeKg
        self.personalBests = personalBests
    }

    public static func of(_ session: WorkoutSession, history: [WorkoutSession]) -> SessionRecap {
        let sets = session.sets.sorted { $0.orderIndex < $1.orderIndex }
        let volume = sets.reduce(0.0) { $0 + Double($1.reps) * max($1.weight ?? 0, 0) }

        func best(_ entries: [SetEntry]) -> Double? {
            entries.compactMap { entry in
                guard let w = entry.weight, w > 0, entry.reps > 0 else { return nil }
                return estimatedOneRepMax(w, reps: entry.reps)
            }.max()
        }
        let earlier = history.filter {
            $0.id != session.id && $0.isCompleted && $0.startedAt < session.startedAt
        }
        var records: [String] = []
        for id in sets.map(\.exerciseId) where !records.contains(id) {
            guard let now = best(sets.filter { $0.exerciseId == id }),
                  let before = best(earlier.flatMap(\.sets).filter { $0.exerciseId == id }),
                  now > before + 0.001 else { continue }
            records.append(id)
        }
        return SessionRecap(totalSets: sets.count, volumeKg: volume, personalBests: records)
    }
}
