import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

@Suite("Exercise swap (W-3)")
struct ExerciseSwapTests {
    private func ex(
        _ id: String, _ pattern: MovementPattern, _ mechanic: Mechanic = .compound,
        muscle: String = "Chest", unit: String = "kg", equipment: Set<Equipment> = [.bodyweight],
        contra: Set<BodyPart> = [], rehab: Set<BodyPart> = [], load: LoadClass = .benchPattern
    ) -> Exercise {
        Exercise(id: id, name: id, primaryMuscle: muscle, unit: unit, equipment: equipment,
                 contraindicatedFor: contra, rehabFor: rehab,
                 movementPattern: pattern, mechanic: mechanic, loadClass: load)
    }

    @Test("only the same movement pattern, never the original")
    func samePatternOnly() {
        let bench = ex("bench", .horizontalPush)
        let pool = [bench, ex("pushup", .horizontalPush, unit: "bodyweight"), ex("ohp", .verticalPush),
                    ex("row", .horizontalPull, muscle: "Back")]
        let ids = ExerciseSwap.candidates(for: bench, in: pool, profile: nil).map(\.exercise.id)
        #expect(ids == ["pushup"])
    }

    @Test("best matches first: same muscle, then same mechanic, then loaded for loaded")
    func ranking() {
        let original = ex("bench", .horizontalPush, muscle: "Chest")
        let pool = [
            ex("tricepsDip", .horizontalPush, muscle: "Triceps"),
            ex("chestIso", .horizontalPush, .isolation, muscle: "Chest"),
            ex("chestBW", .horizontalPush, muscle: "Chest", unit: "bodyweight"),
            ex("chestKg", .horizontalPush, muscle: "Chest"),
        ]
        let result = ExerciseSwap.candidates(for: original, in: pool, profile: nil)
        #expect(result.map(\.exercise.id) == ["chestKg", "chestBW", "chestIso", "tricepsDip"])
        #expect(result[0].sameMuscle && result[0].sameMechanic)
        #expect(!result[3].sameMuscle)
    }

    @Test("an isolation exercise swaps only within its muscle, in either stored language")
    func isolationStaysOnItsMuscle() {
        let curl = ex("curl", .isolation, .isolation, muscle: "Biceps", load: .accessory)
        let pool = [
            ex("hammer", .isolation, .isolation, muscle: "דו-ראשי", load: .accessory),
            ex("calf", .isolation, .isolation, muscle: "Calves", load: .accessory),
        ]
        #expect(ExerciseSwap.candidates(for: curl, in: pool, profile: nil).map(\.exercise.id) == ["hammer"])
        // Another pattern of the same muscle comes after the same pattern.
        let withRow = pool + [ex("cableRow", .horizontalPull, .isolation, muscle: "Biceps")]
        #expect(ExerciseSwap.candidates(for: curl, in: withRow, profile: nil).map(\.exercise.id) == ["hammer", "cableRow"])
    }

    @Test("equipment the user lacks and contraindicated exercises are left out")
    func profileFit() {
        let profile = generatorProfile(equipment: ["dumbbells"], injuries: ["shoulder"])
        let original = ex("bench", .horizontalPush)
        let pool = [
            ex("barbell", .horizontalPush, equipment: [.barbellRack]),
            ex("db", .horizontalPush, equipment: [.dumbbells]),
            ex("hurts", .horizontalPush, equipment: [.dumbbells], contra: [.shoulder]),
        ]
        #expect(ExerciseSwap.candidates(for: original, in: pool, profile: profile).map(\.exercise.id) == ["db"])
    }

    @Test("exercises already in the workout and rehab work are not offered")
    func exclusions() {
        let original = ex("bench", .horizontalPush)
        let pool = [ex("a", .horizontalPush), ex("b", .horizontalPush),
                    ex("rehab", .horizontalPush, muscle: "Rehab", rehab: [.shoulder]),
                    ex("alsoRehabs", .horizontalPush, rehab: [.shoulder])]
        let ids = ExerciseSwap.candidates(for: original, in: pool, profile: nil, excluding: ["a"]).map(\.exercise.id)
        #expect(ids == ["b", "alsoRehabs"])
    }

    @Test("timed cardio swaps only for cardio, and strength work never for cardio")
    func cardioStaysCardio() {
        let row = ex("row", .horizontalPull, muscle: "Back")
        let erg = ex("erg", .horizontalPull, muscle: "Cardio", unit: "min", load: .none)
        let pool = [row, erg, ex("bandRow", .horizontalPull, muscle: "Back", unit: "band", load: .none)]
        #expect(ExerciseSwap.candidates(for: row, in: pool, profile: nil).map(\.exercise.id) == ["bandRow"])
        #expect(ExerciseSwap.candidates(for: erg, in: pool + [ex("bike", .isolation, .isolation, muscle: "Cardio", unit: "min")],
                                        profile: nil).map(\.exercise.id) == ["bike"])
    }

    @Test("every catalog exercise in a generated plan has a swap for a full-gym user")
    func catalogCoverage() {
        let profile = generatorProfile(
            equipment: ["bodyweight", "dumbbells", "barbell_rack", "cable", "machines", "bands", "kettlebells", "pullup_bar"],
            days: 4)
        var n = 0
        let plan = WorkoutTemplateGenerator(profile: profile, language: .english)
            .generateTemplates(allExercises: catalogExercisesEn) { n += 1; return "id\(n)" }
        let byId = Dictionary(uniqueKeysWithValues: catalogExercisesEn.map { ($0.id, $0) })
        for day in plan where !day.template.isPhysio {
            for row in day.exercises {
                let original = byId[row.exerciseId]!
                let options = ExerciseSwap.candidates(for: original, in: catalogExercisesEn, profile: profile)
                #expect(!options.isEmpty, "no swap for \(original.name)")
            }
        }
    }

    @Test("a swap keeps sets, reps, rest, id and order; the weight follows the new exercise")
    func swapKeepsPrescription() {
        let profile = generatorProfile(equipment: ["dumbbells", "barbell_rack"])
        let row = TemplateExercise(id: "r1", templateId: "t", exerciseId: "bench", orderIndex: 2,
                                   defaultSets: 4, defaultReps: 8, defaultWeight: 70, defaultRestSeconds: 150)
        let pushup = ex("pushup", .horizontalPush, unit: "bodyweight", load: .none)
        let swappedBW = ExerciseSwap.swapped(row, to: pushup, profile: profile)
        #expect(swappedBW.id == "r1" && swappedBW.orderIndex == 2 && swappedBW.exerciseId == "pushup")
        #expect(swappedBW.defaultSets == 4 && swappedBW.defaultReps == 8 && swappedBW.defaultRestSeconds == 150)
        #expect(swappedBW.defaultWeight == nil)

        let press = ex("press", .verticalPush, equipment: [.dumbbells], load: .pressPattern)
        let swappedKg = ExerciseSwap.swapped(row, to: press, profile: profile)
        #expect((swappedKg.defaultWeight ?? 0) > 0)
        #expect(swappedKg.defaultWeight != 70)
        #expect(ExerciseSwap.swapped(row, to: press, profile: nil).defaultWeight == nil)
    }

    @Test("a beginner still starts light on a swapped-in loaded exercise with no history")
    func beginnerStartsLight() {
        let profile = generatorProfile(equipment: ["dumbbells"])
        #expect(profile.trainingExperience == "beginner")
        let row = TemplateExercise(id: "r", templateId: "t", exerciseId: "bench", orderIndex: 0,
                                   defaultSets: 3, defaultReps: 10, defaultWeight: 50)
        let swapped = ExerciseSwap.swapped(row, to: ex("db", .horizontalPush, equipment: [.dumbbells]), profile: profile)
        let startLight = LastPerformance.startsLight(
            experience: profile.trainingExperience, isLoaded: true, previous: [])
        #expect(startLight)
        let draft = LastPerformance.draftWeight(
            lastThisSession: nil, previous: [], targetReps: swapped.defaultReps,
            planWeight: swapped.defaultWeight, startLight: startLight)
        #expect(draft == 0)
    }

    @Test("a session's swaps replace only their rows and skip rest rows and unknown ids")
    func applyingSessionSwaps() {
        let rows = [
            TemplateExercise(id: "1", templateId: "t", exerciseId: "bench", orderIndex: 0, defaultSets: 4, defaultReps: 8),
            TemplateExercise(id: "2", templateId: "t", exerciseId: "rest", orderIndex: 1, isRest: true),
            TemplateExercise(id: "3", templateId: "t", exerciseId: "row", orderIndex: 2),
        ]
        let known = ["pushup": ex("pushup", .horizontalPush, unit: "bodyweight", load: .none)]
        let result = ExerciseSwap.applying(
            ["bench": "pushup", "rest": "pushup", "row": "gone"], to: rows,
            exerciseById: { known[$0] }, profile: nil)
        #expect(result.map(\.exerciseId) == ["pushup", "rest", "row"])
        #expect(result[0].defaultSets == 4)
    }
}
