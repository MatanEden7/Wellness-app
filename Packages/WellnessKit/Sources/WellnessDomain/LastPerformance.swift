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

    /// W-2: a beginner's first time on a loaded exercise gets no number — "find
    /// your weight, start light" — because an estimated load can be too heavy for
    /// someone who has never done the lift. True while no weighted set of the
    /// exercise has been logged, in an earlier session or in this one. A missing
    /// profile counts as a beginner, the profile's own default.
    public static func startsLight(
        experience: String?, isLoaded: Bool, previous: [SetEntry], loggedThisSession: [SetEntry] = []
    ) -> Bool {
        guard isLoaded, (experience ?? "beginner") == "beginner" else { return false }
        let weighted = (previous + loggedThisSession).contains { ($0.weight ?? 0) > 0 }
        return !weighted
    }

    /// The weight to put in the entry field before the next set: the set just done
    /// in this session, else last time's (with the increment when earned), else the
    /// plan's. Empty (0) while a beginner is still finding the weight (W-2).
    /// `planFirst` (smart progression, W-7): the plan already holds the next weight,
    /// so it comes before last time's.
    public static func draftWeight(
        lastThisSession: SetEntry?, previous: [SetEntry], targetReps: Int?,
        planWeight: Double?, startLight: Bool, planFirst: Bool = false
    ) -> Double {
        if let weight = lastThisSession?.weight { return weight }
        if startLight { return 0 }
        if planFirst, let planWeight, planWeight > 0 { return planWeight }
        return suggestedWeight(previous: previous, targetReps: targetReps) ?? planWeight ?? 0
    }
}
