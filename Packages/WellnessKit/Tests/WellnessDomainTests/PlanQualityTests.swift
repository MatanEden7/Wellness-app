import Testing
import Foundation
import WellnessModels
@testable import WellnessDomain

/// The plan quality pass: every training-days × goal × equipment combination (and
/// each session length and common injury) must give distinct, sensible days. For
/// gym-goers the plan is the product — a repeated day, a missing pattern or an
/// exercise that hurts loses them.
@Suite("Plan quality")
struct PlanQualityTests {
    struct Combo: CustomTestStringConvertible, Sendable {
        let days: Int
        let goal: String
        let equipment: String
        let minutes: Int
        let injury: String?
        var testDescription: String {
            "\(days)d \(goal) \(equipment) \(minutes)min \(injury ?? "-")"
        }
    }

    static let equipmentSets: [String: [String]] = [
        "bodyweight": ["bodyweight"],
        "home": ["bodyweight", "dumbbells", "bands"],
        "homeBar": ["bodyweight", "dumbbells", "pullup_bar"],
        "gym": ["bodyweight", "dumbbells", "barbell_rack", "machines", "cable", "pullup_bar"],
    ]
    static let goals = ["muscle_gain", "fat_loss", "maintenance"]

    static let combos: [Combo] = {
        var all: [Combo] = []
        for days in 1...7 {
            for goal in goals {
                for equipment in equipmentSets.keys.sorted() {
                    for minutes in [30, 45, 60] {
                        for injury in [nil, "knee", "shoulder", "back"] as [String?] {
                            all.append(Combo(days: days, goal: goal, equipment: equipment,
                                             minutes: minutes, injury: injury))
                        }
                    }
                }
            }
        }
        return all
    }()

    private static let byId = Dictionary(uniqueKeysWithValues: catalogExercisesEn.map { ($0.id, $0) })

    typealias Plan = (profile: UserProfile, days: [(template: WorkoutTemplate, exercises: [TemplateExercise])])

    /// Every combination's plan, generated once for all the tests below.
    private static let plans: [String: Plan] = Dictionary(
        uniqueKeysWithValues: combos.map { ($0.testDescription, generate($0)) })

    private func plan(_ c: Combo) -> Plan { Self.plans[c.testDescription]! }

    private static func generate(_ c: Combo) -> Plan {
        let profile = generatorProfile(
            equipment: Self.equipmentSets[c.equipment]!, injuries: c.injury.map { [$0] } ?? [],
            goal: c.goal, days: c.days)
        var n = 0
        let all = WorkoutTemplateGenerator(profile: profile, language: .english, sessionSeconds: c.minutes * 60)
            .generateTemplates(allExercises: catalogExercisesEn) { n += 1; return "id\(n)" }
        return (profile, all.filter { !$0.template.isPhysio })
    }

    /// Big lifts of `patterns` the profile can do.
    private func canDo(_ patterns: Set<MovementPattern>, _ profile: UserProfile) -> Int {
        catalogExercisesEn.filter {
            patterns.contains($0.pattern) && $0.mechanicOrDefault == .compound && ProfileFit.exerciseFits($0, profile)
        }.count
    }

    private static let push: Set<MovementPattern> = [.horizontalPush, .verticalPush]
    private static let pull: Set<MovementPattern> = [.horizontalPull, .verticalPull]
    private static let legs: Set<MovementPattern> = [.squat, .hinge, .lunge]

    /// How many exercises the profile can do for a day of this name: its big
    /// lifts and the accessories of its muscles. A day whose pool is this small
    /// can't be filled, or varied, by any generator — the catalog is the limit
    /// (e.g. bodyweight only with a bad shoulder leaves one push-up variation).
    private func pool(_ dayName: String, _ profile: UserProfile, bigLiftsOnly: Bool = false) -> Int {
        let (patterns, muscles): (Set<MovementPattern>, Set<MuscleGroup>) = switch dayName.split(separator: " ").first {
        case "Push": (Self.push, [.chest, .shoulders, .triceps])
        case "Pull": (Self.pull, [.back, .biceps])
        case "Legs", "Lower": (Self.legs.union([.coreBrace]), [.quadriceps, .hamstrings, .glutes, .calves, .core])
        case "Upper": (Self.push.union(Self.pull), [.chest, .shoulders, .triceps, .back, .biceps])
        default: (Self.push.union(Self.pull).union(Self.legs).union([.coreBrace]), Set(MuscleGroup.allCases))
        }
        return catalogExercisesEn.filter { e in
            guard ProfileFit.exerciseFits(e, profile) else { return false }
            let muscle = e.primaryMuscle.flatMap { MuscleGroup(legacy: $0) }
            if muscle == .rehab { return false }
            if bigLiftsOnly, e.mechanicOrDefault != .compound || e.pattern == .coreBrace { return false }
            return e.mechanicOrDefault == .compound ? patterns.contains(e.pattern) : muscle.map(muscles.contains) ?? false
        }.count
    }

    /// Room for two different days of this kind: two full days' worth.
    private func canVary(_ dayName: String, _ profile: UserProfile) -> Bool {
        pool(dayName, profile) >= 6
    }

    private func exercises(_ rows: [TemplateExercise]) -> [Exercise] {
        rows.filter { !$0.isRest }.compactMap { Self.byId[$0.exerciseId] }
    }

    @Test("one training day per day of the week, none empty", arguments: combos)
    func dayCount(_ c: Combo) {
        let days = plan(c).days
        #expect(days.count == c.days)
        #expect(days.allSatisfy { !$0.exercises.isEmpty })
    }

    @Test("every training day has at least three exercises", arguments: combos)
    func fullDays(_ c: Combo) {
        let (profile, days) = plan(c)
        for day in days where !day.template.name.hasPrefix("Core") {
            #expect(day.exercises.count >= min(3, pool(day.template.name, profile)),
                    "\(day.template.name) has \(day.exercises.count)")
        }
    }

    @Test("no two days are the same workout, no exercise twice in a day", arguments: combos)
    func distinctDays(_ c: Combo) {
        let (profile, days) = plan(c)
        for day in days {
            let ids = day.exercises.map(\.exerciseId)
            #expect(Set(ids).count == ids.count, "\(day.template.name) repeats an exercise")
        }
        for i in days.indices {
            for j in days.indices where j > i {
                let a = Set(days[i].exercises.map(\.exerciseId))
                let b = Set(days[j].exercises.map(\.exerciseId))
                // With one push-up variation to the user's name, Push A and B can't differ.
                if canVary(days[i].template.name, profile) {
                    #expect(a != b, "\(days[i].template.name) and \(days[j].template.name) are identical")
                }
            }
        }
    }

    /// Main lifts may repeat between "A" and "B" when the user has no others
    /// (a bad shoulder leaves two presses); the share is checked only when there
    /// are enough big lifts for every variation of the day.
    @Test("same-named variations (A / B) share at most half their exercises", arguments: combos)
    func variationsDiffer(_ c: Combo) {
        let (profile, days) = plan(c)
        for i in days.indices where canVary(days[i].template.name, profile) {
            let bigLifts = exercises(days[i].exercises)
                .filter { $0.mechanicOrDefault == .compound && $0.pattern != .coreBrace }
            let siblings = days.filter { $0.template.name.dropLast(2) == days[i].template.name.dropLast(2) }.count
            let roomForAll = [Self.legs, Self.push, Self.pull].allSatisfy { family in
                let used = bigLifts.filter { family.contains($0.pattern) }.count
                return canDo(family, profile) >= siblings * used
            }
            guard roomForAll else { continue }
            for j in days.indices where j > i {
                let a = Set(days[i].exercises.map(\.exerciseId))
                let b = Set(days[j].exercises.map(\.exerciseId))
                let sameKind = days[i].template.name.dropLast(2) == days[j].template.name.dropLast(2)
                guard sameKind, !a.isEmpty, !b.isEmpty else { continue }
                let shared = a.intersection(b).count
                #expect(shared * 2 <= min(a.count, b.count),
                        "\(days[i].template.name) / \(days[j].template.name) share \(shared) of \(min(a.count, b.count))")
            }
        }
    }

    @Test("every week trains a squat or lunge, a hinge, a push and a pull", arguments: combos)
    func majorPatterns(_ c: Combo) {
        let (profile, days) = plan(c)
        let week = Set(days.flatMap { exercises($0.exercises) }.map(\.pattern))
        // Each only when the profile can do one (a bad knee may rule out squats).
        if canDo([.squat, .lunge], profile) > 0 {
            #expect(!week.isDisjoint(with: [.squat, .lunge]), "no knee-dominant leg work")
        }
        if canDo([.hinge], profile) > 0 { #expect(week.contains(.hinge), "no hinge") }
        #expect(!week.isDisjoint(with: [.horizontalPush, .verticalPush]), "no push")
        #expect(!week.isDisjoint(with: [.horizontalPull, .verticalPull]), "no pull")
    }

    @Test("a full-body day has legs, a push and a pull", arguments: combos)
    func fullBodyDays(_ c: Combo) {
        for day in plan(c).days where day.template.name.hasPrefix("Full Body") {
            let patterns = Set(exercises(day.exercises).map(\.pattern))
            #expect(!patterns.isDisjoint(with: [.squat, .lunge, .hinge]), "\(day.template.name): no legs")
            #expect(!patterns.isDisjoint(with: [.horizontalPush, .verticalPush]), "\(day.template.name): no push")
            #expect(!patterns.isDisjoint(with: [.horizontalPull, .verticalPull]), "\(day.template.name): no pull")
        }
    }

    @Test("each session fits the chosen length", arguments: combos)
    func fitsSessionLength(_ c: Combo) {
        for day in plan(c).days {
            let prescriptions = day.exercises.filter { !$0.isRest }.map { row in
                Prescription(
                    sets: row.defaultSets, reps: row.defaultReps ?? 10, restSeconds: row.defaultRestSeconds ?? 60,
                    isCompound: Self.byId[row.exerciseId]?.mechanicOrDefault == .compound)
            }
            let seconds = WorkoutProgramming.sessionDurationSeconds(prescriptions)
            #expect(seconds <= c.minutes * 60, "\(day.template.name): \(seconds / 60) min for a \(c.minutes)-min session")
        }
    }

    @Test("no exercise is contraindicated or needs equipment the user lacks", arguments: combos)
    func safeAndAvailable(_ c: Combo) {
        let (profile, days) = plan(c)
        for day in days {
            for exercise in exercises(day.exercises) {
                #expect(ProfileFit.exerciseFits(exercise, profile), "\(day.template.name): \(exercise.name)")
            }
        }
    }

    @Test("days are ordered compounds first and use only training exercises", arguments: combos)
    func orderingAndContent(_ c: Combo) {
        for day in plan(c).days {
            let list = exercises(day.exercises)
            let ranks = list.map { WorkoutProgramming.orderRank($0.pattern, $0.mechanicOrDefault) }
            #expect(ranks == ranks.sorted(), "\(day.template.name) is out of order")
            for exercise in list {
                let muscle = exercise.primaryMuscle.flatMap { MuscleGroup(legacy: $0) }
                #expect(muscle != .rehab, "\(day.template.name): rehab drill \(exercise.name) in a training day")
                // A timed cardio piece (rowing machine, burpees for minutes) can't take sets × reps.
                #expect(muscle != .cardio && ExerciseUnit(legacy: exercise.unit) != .minutes,
                        "\(day.template.name): cardio \(exercise.name) in a strength day")
            }
        }
    }
}
