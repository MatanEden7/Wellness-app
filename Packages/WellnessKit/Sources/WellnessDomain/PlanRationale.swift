import Foundation
import WellnessModels

/// "Why this plan" (W-4): the facts behind a generated template, for three plain
/// lines on the template screen: the split, sets × reps with rest, and how to
/// progress. Read from the template's own rows, so an edited template explains
/// what it now holds; the split and reps-in-reserve come from the profile, as
/// the generator used them.
public struct PlanRationale: Equatable, Sendable {
    /// Nil for a physiotherapy template, which is not part of the weekly split.
    public let split: WorkoutSplit?
    /// How many times a week each trained muscle gets worked under the split.
    public let sessionsPerMusclePerWeek: Int
    public let sets: Int
    public let reps: Int
    /// The longest and shortest rest in the template (big lifts / small ones).
    /// Equal when every exercise rests the same.
    public let longRestSeconds: Int
    public let shortRestSeconds: Int
    public let repsInReserve: Int
    public let incrementKg: Double

    public var isPhysio: Bool { split == nil }
    public var hasTwoRests: Bool { longRestSeconds != shortRestSeconds }

    /// Nil when the template was not generated or holds no exercise.
    /// - Parameter split: the split the plan was built on
    ///   (`WorkoutTemplateGenerator.split(allExercises:)`); defaults to the one
    ///   for the profile's number of days.
    public static func forTemplate(
        _ template: WorkoutTemplate, exercises: [TemplateExercise], profile: UserProfile,
        split planSplit: WorkoutSplit? = nil
    ) -> PlanRationale? {
        guard template.origin == .generated else { return nil }
        let rows = exercises.filter { !$0.isRest }
        guard !rows.isEmpty else { return nil }
        let scheme = WorkoutProgramming.schemeFor(template.isPhysio ? "mobility_rehab" : profile.goal)
        let rests = rows.compactMap(\.defaultRestSeconds).filter { $0 > 0 }
        let split = template.isPhysio ? nil : planSplit ?? WorkoutSplit.forDays(profile.trainingDaysPerWeek)
        return PlanRationale(
            split: split,
            sessionsPerMusclePerWeek: split.map { $0.sessionsPerMuscle(days: profile.trainingDaysPerWeek) } ?? 0,
            sets: mostCommon(rows.map(\.defaultSets)) ?? scheme.sets,
            reps: mostCommon(rows.compactMap(\.defaultReps)) ?? scheme.reps,
            longRestSeconds: rests.max() ?? scheme.compoundRestSeconds,
            shortRestSeconds: rests.min() ?? scheme.isolationRestSeconds,
            repsInReserve: scheme.repsInReserve,
            incrementKg: LastPerformance.defaultIncrementKg
        )
    }

    /// The most frequent value; ties go to the larger one, so 4×8 beats a single 3×8.
    static func mostCommon(_ values: [Int]) -> Int? {
        let counts = Dictionary(values.map { ($0, 1) }, uniquingKeysWith: +)
        return counts.max { ($0.value, $0.key) < ($1.value, $1.key) }?.key
    }
}

extension WorkoutSplit {
    /// Full body trains everything every session; the other splits reach each
    /// muscle twice a week at the days they are built for.
    /// A broader split used for more days (when the user's equipment can't fill
    /// the usual one) reaches each muscle more often.
    public func sessionsPerMuscle(days: Int) -> Int {
        let training = min(max(days, 1), 6)
        return switch self {
        case .fullBody: training
        case .upperLower: max(training / 2, 1)
        case .upperLowerPushPullLegs, .pushPullLegs: 2
        }
    }
}
