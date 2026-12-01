import Testing
import Foundation
import WellnessModels
import WellnessPersistence
import WellnessTestSupport

@Suite("WorkoutTemplateStore contract")
struct WorkoutTemplateStoreContractTests {

    private func tex(_ id: String, template: String = "t", order: Int = 0, weight: Double? = nil) -> TemplateExercise {
        Fixture.templateExercise(id: id, templateId: template, orderIndex: order, sets: 4, reps: 8, weight: weight)
    }

    @Test("insert stores the template with its exercises", arguments: StoreBackend.allCases)
    func insertRoundTrips(backend: StoreBackend) async throws {
        let templates = try backend.makeStores().workoutTemplates
        let template = Fixture.workoutTemplate(
            id: "t", name: "Push Day", notes: "heavy", origin: .generated, customRest: true,
            isFavorite: true, exercises: [tex("a", weight: 60)], kind: .physio)
        try await templates.insertWorkoutTemplate(template)

        #expect(try await templates.workoutTemplate(byId: "t") == template)
        #expect(try await templates.allWorkoutTemplates() == [template])
        #expect(try await templates.workoutTemplate(byId: "missing") == nil)
    }

    @Test("exercises come back in orderIndex order whatever order they were inserted in",
          arguments: StoreBackend.allCases)
    func exercisesAreOrdered(backend: StoreBackend) async throws {
        let templates = try backend.makeStores().workoutTemplates
        try await templates.insertWorkoutTemplate(Fixture.workoutTemplate(
            id: "t", exercises: [tex("c", order: 2), tex("a", order: 0), tex("b", order: 1)]))

        #expect(try await templates.templateExercises(byTemplateId: "t").map(\.id) == ["a", "b", "c"])
        #expect(try await templates.workoutTemplate(byId: "t")?.exercises.map(\.id) == ["a", "b", "c"])
        #expect(try await templates.allWorkoutTemplates().first?.exercises.map(\.id) == ["a", "b", "c"])
    }

    @Test("insert of an existing id upserts instead of duplicating", arguments: StoreBackend.allCases)
    func insertUpserts(backend: StoreBackend) async throws {
        let templates = try backend.makeStores().workoutTemplates
        try await templates.insertWorkoutTemplate(Fixture.workoutTemplate(id: "t", name: "Old", exercises: [tex("a")]))
        try await templates.insertWorkoutTemplate(Fixture.workoutTemplate(id: "t", name: "New", exercises: [tex("a")]))

        let all = try await templates.allWorkoutTemplates()
        #expect(all.count == 1)
        #expect(all.first?.name == "New")
        #expect(try await templates.templateExercises(byTemplateId: "t").count == 1)
    }

    @Test("update changes name and notes but keeps origin, customRest, favorite and exercises",
          arguments: StoreBackend.allCases)
    func updateKeepsProtectedFields(backend: StoreBackend) async throws {
        let templates = try backend.makeStores().workoutTemplates
        try await templates.insertWorkoutTemplate(Fixture.workoutTemplate(
            id: "w", name: "Push", origin: .generated, customRest: true, isFavorite: true,
            exercises: [tex("a", template: "w")]))

        // A caller rebuilding the model from scratch, with defaults for the protected fields.
        try await templates.updateWorkoutTemplate(Fixture.workoutTemplate(
            id: "w", name: "Push v2", notes: "new notes", origin: .user))

        let stored = try #require(try await templates.workoutTemplate(byId: "w"))
        #expect(stored.name == "Push v2")
        #expect(stored.notes == "new notes")
        #expect(stored.isFavorite)
        #expect(stored.customRest)
        #expect(stored.origin == .generated)
        #expect(stored.exercises.map(\.id) == ["a"])
    }

    @Test("update of an id that does not exist stores nothing", arguments: StoreBackend.allCases)
    func updateOfMissingIsNoOp(backend: StoreBackend) async throws {
        let templates = try backend.makeStores().workoutTemplates
        try await templates.updateWorkoutTemplate(Fixture.workoutTemplate(id: "ghost"))
        #expect(try await templates.allWorkoutTemplates().isEmpty)
    }

    @Test("setWorkoutTemplateFavorite stars and unstars without touching content", arguments: StoreBackend.allCases)
    func favoriteToggles(backend: StoreBackend) async throws {
        let templates = try backend.makeStores().workoutTemplates
        try await templates.insertWorkoutTemplate(Fixture.workoutTemplate(id: "t", name: "Push", customRest: true))

        try await templates.setWorkoutTemplateFavorite(id: "t", isFavorite: true)
        #expect(try await templates.workoutTemplate(byId: "t")?.isFavorite == true)
        try await templates.setWorkoutTemplateFavorite(id: "t", isFavorite: false)

        let stored = try #require(try await templates.workoutTemplate(byId: "t"))
        #expect(stored.isFavorite == false)
        #expect(stored.name == "Push")
        #expect(stored.customRest)
    }

    @Test("delete hides the template from every read method and removes its exercises",
          arguments: StoreBackend.allCases)
    func deleteHidesTemplateAndChildren(backend: StoreBackend) async throws {
        let templates = try backend.makeStores().workoutTemplates
        try await templates.insertWorkoutTemplate(Fixture.workoutTemplate(id: "gone", exercises: [tex("ga", template: "gone")]))
        try await templates.insertWorkoutTemplate(Fixture.workoutTemplate(id: "kept", exercises: [tex("ka", template: "kept")]))

        try await templates.deleteWorkoutTemplate(id: "gone")

        #expect(try await templates.workoutTemplate(byId: "gone") == nil)
        #expect(try await templates.allWorkoutTemplates().map(\.id) == ["kept"])
        #expect(try await templates.templateExercises(byTemplateId: "gone").isEmpty)
        #expect(try await templates.templateExercises(byTemplateId: "kept").map(\.id) == ["ka"])
    }

    @Test("re-inserting a deleted template id revives it", arguments: StoreBackend.allCases)
    func reinsertRevives(backend: StoreBackend) async throws {
        let templates = try backend.makeStores().workoutTemplates
        try await templates.insertWorkoutTemplate(Fixture.workoutTemplate(id: "t", name: "A"))
        try await templates.deleteWorkoutTemplate(id: "t")
        try await templates.insertWorkoutTemplate(Fixture.workoutTemplate(id: "t", name: "B"))

        #expect(try await templates.allWorkoutTemplates().map(\.name) == ["B"])
    }

    @Test("exercise methods add, rewrite and remove one exercise; the template carries the result",
          arguments: StoreBackend.allCases)
    func exerciseLifecycle(backend: StoreBackend) async throws {
        let templates = try backend.makeStores().workoutTemplates
        try await templates.insertWorkoutTemplate(Fixture.workoutTemplate(id: "t", exercises: [tex("a", order: 0)]))
        try await templates.insertWorkoutTemplate(Fixture.workoutTemplate(id: "other", exercises: [tex("o", template: "other")]))

        try await templates.insertTemplateExercise(tex("b", order: 1))
        #expect(try await templates.templateExercises(byTemplateId: "t").map(\.id) == ["a", "b"])

        try await templates.updateTemplateExercise(tex("a", order: 0, weight: 82.5))
        let rewritten = try await templates.templateExercises(byTemplateId: "t")
        #expect(rewritten.first { $0.id == "a" }?.defaultWeight == 82.5)
        #expect(rewritten.first { $0.id == "b" }?.defaultWeight == nil)

        try await templates.deleteTemplateExercise(id: "a")
        #expect(try await templates.templateExercises(byTemplateId: "t").map(\.id) == ["b"])
        #expect(try await templates.workoutTemplate(byId: "t")?.exercises.map(\.id) == ["b"])
        #expect(try await templates.templateExercises(byTemplateId: "other").map(\.id) == ["o"])
    }

    @Test("insertTemplateExercise of an existing id upserts; updating a missing exercise stores nothing",
          arguments: StoreBackend.allCases)
    func exerciseUpsertAndMissingUpdate(backend: StoreBackend) async throws {
        let templates = try backend.makeStores().workoutTemplates
        try await templates.insertWorkoutTemplate(Fixture.workoutTemplate(id: "t", exercises: [tex("a", weight: 40)]))
        try await templates.insertTemplateExercise(tex("a", weight: 50))
        try await templates.updateTemplateExercise(tex("ghost"))

        let exercises = try await templates.templateExercises(byTemplateId: "t")
        #expect(exercises.map(\.id) == ["a"])
        #expect(exercises.first?.defaultWeight == 50)
    }
}
