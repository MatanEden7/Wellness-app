import Foundation
import WellnessModels

/// What the user did on an exercise last time, and whether to add weight.
public enum LastPerformance {
    /// The standard step for barbell and machine work.
    public static let defaultIncrementKg = 2.5

    /// The sets of `exerciseId` from the most recent finished session (other than
    /// `excludingSessionId`) that has any, in the order they were done.
    public static func previousSets(
        exerciseId: String, in sessions: [WorkoutSession], excludingSessionId: String? = nil
    ) -> [SetEntry] {
        let latest = sessions
            .filter { $0.id != excludingSessionId && $0.isCompleted && $0.sets.contains { $0.exerciseId == exerciseId } }
            .max { $0.startedAt < $1.startedAt }
        return (latest?.sets ?? [])
            .filter { $0.exerciseId == exerciseId }
            .sorted { $0.orderIndex < $1.orderIndex }
    }

    /// Double progression: when every set last time used the same weight and
    /// reached `targetReps`, suggest that weight plus `increment`; otherwise the
    /// same weight again. Nil when there is no loaded history.
    public static func suggestedWeight(
        previous: [SetEntry], targetReps: Int?, increment: Double = defaultIncrementKg
    ) -> Double? {
        let weights = previous.compactMap(\.weight).filter { $0 > 0 }
        guard let top = weights.max(), weights.count == previous.count else { return weights.max() }
        guard let target = targetReps, target > 0,
              weights.allSatisfy({ $0 == top }),
              previous.allSatisfy({ $0.reps >= target }) else { return top }
        return top + increment
    }

    /// The previous set to compare the `index`-th set against: the same position, or
    /// the last set when this session goes past last time's count.
    public static func comparable(_ previous: [SetEntry], at index: Int) -> SetEntry? {
        guard !previous.isEmpty else { return nil }
        return previous[min(index, previous.count - 1)]
    }
}
