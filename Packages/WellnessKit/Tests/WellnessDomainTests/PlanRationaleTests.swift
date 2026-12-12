import Testing
import Foundation
import WellnessModels
@testable import WellnessDomain

@Suite("Why this plan (W-4)")
struct PlanRationaleTests {
    private let all = ["bodyweight", "dumbbells", "barbell_rack", "cable", "machines"]

    private func generated(_ p: UserProfile) -> [(template: WorkoutTemplate, exercises: [TemplateExercise])] {
        var n = 0
        return WorkoutTemplateGenerator(profile: p, language: .english).generateTemplates(
            allExercises: catalogExercisesEn
        ) { n += 1; return "id\(n)" }
    }

    @Test("a generated template explains its split, scheme and progression")
    func generatedTemplate() throws {
        let p = generatorProfile(equipment: all, goal: "muscle_gain", days: 6)
        let first = try #require(generated(p).first)
        let r = try #require(PlanRationale.forTemplate(first.template, exercises: first.exercises, profile: p))
        #expect(r.split == .pushPullLegs)
        #expect(r.sessionsPerMusclePerWeek == 2)
        #expect(r.sets == 4 && r.reps == 8)
        #expect(r.longRestSeconds == 150 && r.shortRestSeconds == 75 && r.hasTwoRests)
        #expect(r.repsInReserve == 2)
        #expect(r.incrementKg == 2.5)
    }

    @Test("full body counts every training day for each muscle", arguments: [1, 2, 3])
    func fullBodyFrequency(days: Int) throws {
        let p = generatorProfile(equipment: all, days: days)
        let first = try #require(generated(p).first)
        let r = try #require(PlanRationale.forTemplate(first.template, exercises: first.exercises, profile: p))
        #expect(r.split == .fullBody)
        #expect(r.sessionsPerMusclePerWeek == days)
    }

    @Test("an edited template explains what it now holds")
    func editedRows() {
        let t = WorkoutTemplate(id: "t", name: "Push A", origin: .generated)
        let rows = [
            TemplateExercise(id: "1", templateId: "t", exerciseId: "a", orderIndex: 0, defaultSets: 5, defaultReps: 5, defaultRestSeconds: 180),
            TemplateExercise(id: "2", templateId: "t", exerciseId: "b", orderIndex: 1, defaultSets: 5, defaultReps: 5, defaultRestSeconds: 180),
            TemplateExercise(id: "r", templateId: "t", exerciseId: "rest", orderIndex: 2, defaultRestSeconds: 30, isRest: true),
            TemplateExercise(id: "3", templateId: "t", exerciseId: "c", orderIndex: 3, defaultSets: 3, defaultReps: 12, defaultRestSeconds: 180),
        ]
        let r = PlanRationale.forTemplate(t, exercises: rows, profile: generatorProfile(days: 4))
        #expect(r?.sets == 5 && r?.reps == 5)
        #expect(r?.hasTwoRests == false)
        #expect(r?.split == .upperLower)
    }

    @Test("user templates and empty ones have no rationale")
    func notGenerated() {
        let row = TemplateExercise(id: "1", templateId: "t", exerciseId: "a", orderIndex: 0, defaultReps: 8)
        #expect(PlanRationale.forTemplate(
            WorkoutTemplate(id: "t", name: "Mine", origin: .user), exercises: [row], profile: generatorProfile()) == nil)
        #expect(PlanRationale.forTemplate(
            WorkoutTemplate(id: "t", name: "Gen", origin: .generated), exercises: [], profile: generatorProfile()) == nil)
    }

    @Test("a physio template has no split and uses the rehab scheme")
    func physio() throws {
        let p = generatorProfile(equipment: all, injuries: ["knee"])
        let physio = try #require(generated(p).first { $0.template.isPhysio })
        let r = try #require(PlanRationale.forTemplate(physio.template, exercises: physio.exercises, profile: p))
        #expect(r.isPhysio)
        #expect(r.repsInReserve == 4)
        #expect(r.sets == 2 && r.reps == 12)
    }

    @Test("ties in the most common value go to the larger one")
    func mostCommon() {
        #expect(PlanRationale.mostCommon([3, 4]) == 4)
        #expect(PlanRationale.mostCommon([3, 3, 4]) == 3)
        #expect(PlanRationale.mostCommon([]) == nil)
    }
}
