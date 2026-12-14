import Testing
import Foundation
import WellnessModels
import WellnessCatalog
import WellnessTestSupport
@testable import WellnessServices

@Suite("ContentLanguageService")
struct ContentLanguageServiceTests {
    private func service(_ s: StoreSet) -> ContentLanguageService {
        ContentLanguageService(
            food: s.foods, exercise: s.exercises, mealTemplate: s.mealTemplates,
            workoutTemplate: s.workoutTemplates, event: s.events, profile: s.profile)
    }

    private let hebrewLetters = CharacterSet(charactersIn: "\u{05D0}"..."\u{05EA}")
    private func hasHebrew(_ text: String) -> Bool { text.unicodeScalars.contains { hebrewLetters.contains($0) } }

    @Test func languageSwitchLeavesUserRenamesAlone() async throws {
        let s = try StoreBackend.swiftData.makeStores()
        let starter = Catalog.foods[0]
        var renamed = starter.toFoodItem(language: .english)
        renamed.name = "My own name"
        try await s.foods.insertFood(renamed)
        let untouched = Catalog.foods[1]
        try await s.foods.insertFood(untouched.toFoodItem(language: .english))

        _ = try await service(s).switchTo(.hebrew)

        let foods = try await s.foods.allFoods()
        #expect(foods.first { $0.id == starter.id }?.name == "My own name")
        #expect(foods.first { $0.id == untouched.id }?.name == untouched.nameHe)
    }

    @Test("switching to Hebrew renames catalog foods and exercises, and back to English restores them")
    func catalogRoundTrip() async throws {
        let s = try StoreBackend.swiftData.makeStores()
        let food = Catalog.foods[0]
        let exercise = Catalog.exercises[0]
        try await s.foods.insertFood(food.toFoodItem(language: .english))
        try await s.exercises.insertExercise(exercise.toExercise(language: .english))
        let service = service(s)

        let toHebrew = try await service.switchTo(.hebrew)
        #expect(toHebrew.catalogRows == 2)
        #expect(try await s.foods.food(byId: food.id)?.name == food.nameHe)
        let he = try #require(try await s.exercises.exercise(byId: exercise.id))
        #expect(he.name == exercise.nameHe)
        #expect(he.primaryMuscle == exercise.primaryMuscleHe)
        #expect(he.notes == exercise.notesHe)

        let toEnglish = try await service.switchTo(.english)
        #expect(toEnglish.catalogRows == 2)
        #expect(try await s.foods.food(byId: food.id)?.name == food.name)
        let en = try #require(try await s.exercises.exercise(byId: exercise.id))
        #expect(en.name == exercise.name)
        #expect(en.primaryMuscle == exercise.primaryMuscle)
        #expect(en.notes == exercise.notes)
    }

    @Test("switching to the language the rows are already in changes nothing")
    func sameLanguageIsEmpty() async throws {
        let s = try StoreBackend.swiftData.makeStores()
        try await s.foods.insertFood(Catalog.foods[0].toFoodItem(language: .hebrew))
        try await s.exercises.insertExercise(Catalog.exercises[0].toExercise(language: .hebrew))

        let change = try await service(s).switchTo(.hebrew)

        #expect(change.isEmpty)
        #expect(change.catalogRows == 0 && change.templates == 0 && change.events == 0)
    }

    @Test("a user-created food and a user-created exercise keep their names in both directions")
    func userRowsUntouched() async throws {
        let s = try StoreBackend.swiftData.makeStores()
        try await s.foods.insertFood(Fixture.food(id: "mine", name: "Grandma's soup"))
        try await s.exercises.insertExercise(Fixture.exercise(id: "mine-ex", name: "Sandbag carry"))
        let service = service(s)

        _ = try await service.switchTo(.hebrew)
        _ = try await service.switchTo(.english)

        #expect(try await s.foods.food(byId: "mine")?.name == "Grandma's soup")
        #expect(try await s.exercises.exercise(byId: "mine-ex")?.name == "Sandbag carry")
    }

    @Test("a renamed catalog exercise is left alone, like a renamed food (SET-6)")
    func renamedExerciseUntouched() async throws {
        let s = try StoreBackend.swiftData.makeStores()
        var renamed = Catalog.exercises[0].toExercise(language: .english)
        renamed.name = "My lift"
        try await s.exercises.insertExercise(renamed)

        let change = try await service(s).switchTo(.hebrew)

        #expect(try await s.exercises.exercise(byId: renamed.id)?.name == "My lift")
        #expect(change.catalogRows == 0)
    }

    @Test("with a profile, templates are regenerated in the new language; without one they are not")
    func templatesNeedAProfile() async throws {
        let withoutProfile = try StoreBackend.swiftData.makeStores()
        for f in Catalog.foods { try await withoutProfile.foods.insertFood(f.toFoodItem(language: .english)) }
        for e in Catalog.exercises { try await withoutProfile.exercises.insertExercise(e.toExercise(language: .english)) }
        let none = try await service(withoutProfile).switchTo(.hebrew)
        #expect(none.templates == 0)

        let withProfile = try StoreBackend.swiftData.makeStores()
        for f in Catalog.foods { try await withProfile.foods.insertFood(f.toFoodItem(language: .english)) }
        for e in Catalog.exercises { try await withProfile.exercises.insertExercise(e.toExercise(language: .english)) }
        try await withProfile.profile.saveProfile(Fixture.profile(equipment: ["dumbbells", "barbell_rack"]))
        let some = try await service(withProfile).switchTo(.hebrew)
        #expect(some.templates > 0)
        let names = try await withProfile.mealTemplates.allMealTemplates().map(\.name)
        #expect(!names.isEmpty && names.allSatisfy(hasHebrew))
    }

    @Test("stock calendar labels follow the language; a custom title and a templated event keep theirs")
    func eventTitles() async throws {
        let s = try StoreBackend.swiftData.makeStores()
        try await s.events.insertScheduledEvent(Fixture.event(id: "lunch", title: "Lunch", type: .meal))
        try await s.events.insertScheduledEvent(Fixture.event(id: "sleep", title: "Whatever", type: .sleep))
        try await s.events.insertScheduledEvent(Fixture.event(id: "mine", title: "Team dinner", type: .meal))
        let service = service(s)

        let change = try await service.switchTo(.hebrew)

        #expect(try await s.events.scheduledEvent(byId: "lunch")?.title == "ארוחת צהריים")
        #expect(try await s.events.scheduledEvent(byId: "sleep")?.title == "שינה")   // keyed on type, not title
        #expect(try await s.events.scheduledEvent(byId: "mine")?.title == "Team dinner")
        #expect(change.events == 2)
        #expect(!change.isEmpty)

        _ = try await service.switchTo(.english)
        #expect(try await s.events.scheduledEvent(byId: "lunch")?.title == "Lunch")
        #expect(try await s.events.scheduledEvent(byId: "sleep")?.title == "Sleep")
    }

    @Test("ContentLanguageChange.isEmpty is true only when nothing changed in any of the three steps")
    func isEmptyCases() {
        #expect(ContentLanguageChange(catalogRows: 0, templates: 0, events: 0).isEmpty)
        #expect(!ContentLanguageChange(catalogRows: 1, templates: 0, events: 0).isEmpty)
        #expect(!ContentLanguageChange(catalogRows: 0, templates: 1, events: 0).isEmpty)
        #expect(!ContentLanguageChange(catalogRows: 0, templates: 0, events: 1).isEmpty)
    }

    @Test("Tzameret foods switch language in one batch; a renamed one is left alone")
    func tzameretRelabel() async throws {
        let s = try StoreBackend.swiftData.makeStores()
        // Two rows with an English name, so the switch has something to change.
        let withEnglish = Catalog.tzameretFoods.filter { $0.name != nil && $0.name != $0.nameHe }
        let food = try #require(withEnglish.first)
        let renamedSource = try #require(withEnglish.dropFirst().first)
        try await s.foods.insertFood(food.toFoodItem(language: .hebrew))
        var renamed = renamedSource.toFoodItem(language: .hebrew)
        renamed.name = "My own name"
        try await s.foods.insertFood(renamed)

        let change = try await service(s).switchTo(.english)
        #expect(change.catalogRows == 1)
        let foods = try await s.foods.allFoods()
        #expect(foods.first { $0.id == food.id }?.name == food.displayName(.english))
        #expect(foods.first { $0.id == renamedSource.id }?.name == "My own name")

        // Already in the target language: nothing to change.
        #expect(try await service(s).switchTo(.english).catalogRows == 0)
    }
}
