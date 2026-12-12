import Foundation
import WellnessModels

/// W-3: swapping one exercise of a workout or template for a similar one — the
/// machine is taken, or the user dislikes the exercise. A swap keeps the plan's
/// sets, reps and rest; only the exercise (and its starting weight) changes.
public enum ExerciseSwap {

    /// One alternative, with why it ranks where it does.
    public struct Candidate: Sendable, Equatable {
        public let exercise: Exercise
        public let sameMuscle: Bool
        public let sameMechanic: Bool

        public init(exercise: Exercise, sameMuscle: Bool, sameMechanic: Bool) {
            self.exercise = exercise
            self.sameMuscle = sameMuscle
            self.sameMechanic = sameMechanic
        }
    }

    /// Exercises that can stand in for `original`: the same movement pattern (an
    /// exercise of the catch-all isolation pattern swaps for any exercise of the
    /// same muscle, same pattern first),
    /// fitting the profile's equipment and injuries, never the original itself or
    /// an id in `excluding` (already in the workout). Best matches first: same
    /// muscle, then same mechanic, then a loaded exercise for a loaded one; ties
    /// keep the order of `pool`, so the list is stable.
    ///
    /// - Parameter canonicalMuscle: resolves an exercise's muscle text (stored in
    ///   either language) the way the generator does.
    public static func candidates(
        for original: Exercise,
        in pool: [Exercise],
        profile: UserProfile?,
        excluding: Set<String> = [],
        canonicalMuscle: (Exercise) -> String? = { $0.primaryMuscle }
    ) -> [Candidate] {
        func muscle(_ e: Exercise) -> MuscleGroup? {
            canonicalMuscle(e).flatMap { MuscleGroup(legacy: $0) }
        }
        let originalMuscle = muscle(original)
        let originalLoaded = isLoaded(original)
        // Rehab work only swaps for rehab work, timed cardio for cardio, and the
        // other way round.
        let originalIsRehab = originalMuscle == .rehab
        let originalIsCardio = WorkoutTemplateGenerator.isTimedCardio(original, canonicalMuscle(original))

        var ranked: [(candidate: Candidate, score: Int, index: Int)] = []
        for (index, exercise) in pool.enumerated() {
            guard exercise.id != original.id, !excluding.contains(exercise.id) else { continue }
            let exerciseMuscle = muscle(exercise)
            let samePattern = exercise.pattern == original.pattern
            if originalIsCardio {
                // Any cardio stands in for cardio: a bike for a rowing machine.
            } else if original.pattern == .isolation {
                // "Isolation" is a catch-all pattern: a curl is not a calf raise,
                // but a face pull can stand in for a rear-delt raise.
                guard originalMuscle != nil, exerciseMuscle == originalMuscle else { continue }
            } else {
                guard samePattern else { continue }
            }
            guard (exerciseMuscle == .rehab) == originalIsRehab,
                  WorkoutTemplateGenerator.isTimedCardio(exercise, canonicalMuscle(exercise)) == originalIsCardio
            else { continue }
            if let profile, !ProfileFit.exerciseFits(exercise, profile) { continue }

            let sameMuscle = originalMuscle != nil && exerciseMuscle == originalMuscle
            let sameMechanic = exercise.mechanicOrDefault == original.mechanicOrDefault
            let score = (samePattern ? 8 : 0) + (sameMuscle ? 4 : 0) + (sameMechanic ? 2 : 0)
                + (isLoaded(exercise) == originalLoaded ? 1 : 0)
            ranked.append((Candidate(exercise: exercise, sameMuscle: sameMuscle, sameMechanic: sameMechanic),
                           score, index))
        }
        return ranked
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.index < $1.index }
            .map(\.candidate)
    }

    /// `row` with `replacement` in place of its exercise: same id, order, sets,
    /// reps and rest. The weight is re-estimated for the new exercise (a dumbbell
    /// press does not take a barbell's load), nil for an unloaded one or without a
    /// profile. A beginner still sees "start light" in the session for a loaded
    /// exercise with no history (`LastPerformance.startsLight`).
    public static func swapped(
        _ row: TemplateExercise, to replacement: Exercise, profile: UserProfile?
    ) -> TemplateExercise {
        var copy = row
        copy.exerciseId = replacement.id
        copy.defaultWeight = profile.flatMap { profile in
            WorkoutProgramming.startingWeightKg(
                loadClass: replacement.loadClassOrDefault,
                unit: replacement.unit,
                bodyweightKg: profile.weightKg,
                sex: profile.sex,
                experience: profile.trainingExperience,
                ageYears: profile.ageYears,
                reps: row.defaultReps ?? 10,
                ownsLoadEquipment: ProfileFit.ownsLoadEquipment(for: replacement, profile)
            )
        }
        return copy
    }

    /// A session's plan rows with this session's swaps applied
    /// (`originalExerciseId -> replacementExerciseId`). Rows whose replacement is
    /// no longer known keep their original exercise.
    public static func applying(
        _ swaps: [String: String],
        to rows: [TemplateExercise],
        exerciseById: (String) -> Exercise?,
        profile: UserProfile?
    ) -> [TemplateExercise] {
        rows.map { row in
            guard !row.isRest, let newId = swaps[row.exerciseId], newId != row.exerciseId,
                  let replacement = exerciseById(newId) else { return row }
            return swapped(row, to: replacement, profile: profile)
        }
    }

    private static func isLoaded(_ exercise: Exercise) -> Bool {
        ExerciseUnit(legacy: exercise.unit)?.isLoaded ?? true
    }
}
