import Testing
import Foundation
import WellnessModels
import WellnessCatalog
import WellnessDomain
import WellnessTestSupport
@testable import WellnessServices

private func seededProfile(trainingDays: Int = 4, meals: String = "3") -> UserProfile {
    SetupEngine.createUserProfile(
        sex: "male", ageYears: 30, heightCm: 180, weightKg: 82,
        goal: "muscle_gain", activityLevel: "moderate",
        trainingDaysPerWeek: trainingDays, trainingExperience: "intermediate",
        equipment: ["dumbbells", "barbell_rack"],
        dietType: "omnivore", mealCountPerDay: meals
    )
}

@Suite("ContentRegenerationService")
struct ContentRegenerationServiceTests {

    @Test func contentRegeneration() async throws {
        let stores = try StoreBackend.swiftData.makeStores()

        let language: AppLanguage = .english
        for starter in Catalog.foods {
            try await stores.foods.insertFood(starter.toFoodItem(language: language))
        }
        for starter in Catalog.exercises {
            try await stores.exercises.insertExercise(starter.toExercise(language: language))
        }

        let profile = seededProfile()
        try await stores.profile.saveProfile(profile)

        let regen = ContentRegenerationService(
            food: stores.foods, mealTemplate: stores.mealTemplates,
            workoutTemplate: stores.workoutTemplates, exercise: stores.exercises
        )

        let preview1 = try await regen.preview()
        #expect(preview1.isEmpty)

        let count = try await regen.regenerate(profile: profile, language: .english, now: at(2026, 3, 4, 10))
        #expect(count > 0)

        let preview2 = try await regen.preview()
        #expect(!preview2.isEmpty)

        // Regenerate again — should replace, not accumulate
        let count2 = try await regen.regenerate(profile: profile, language: .english, now: at(2026, 3, 4, 10))
        #expect(count2 > 0)

        let allWorkout = try await stores.workoutTemplates.allWorkoutTemplates()
        let allMeal = try await stores.mealTemplates.allMealTemplates()
        #expect(allWorkout.allSatisfy { $0.origin == .generated })
        #expect(allMeal.allSatisfy { $0.origin == .generated })
    }

    @Test func regenerationKeepsFavoritesAndRepairsDanglingEvents() async throws {
        let s = try StoreBackend.swiftData.makeStores()
        for f in Catalog.foods { try await s.foods.insertFood(f.toFoodItem(language: .english)) }
        for e in Catalog.exercises { try await s.exercises.insertExercise(e.toExercise(language: .english)) }
        let profile = seededProfile(trainingDays: 3)
        let regen = ContentRegenerationService(
            food: s.foods, mealTemplate: s.mealTemplates, workoutTemplate: s.workoutTemplates,
            exercise: s.exercises, event: s.events
        )

        let first = try await regen.regenerateDetailed(profile: profile, language: .english, now: at(2026, 3, 4, 10))
        #expect(!first.scheduleRebuilt)   // nothing pointed at the old templates yet

        // Star the first workout, give the calendar events pointing at the templates, plus a user event.
        try await s.workoutTemplates.setWorkoutTemplateFavorite(id: first.workouts[0].id, isFavorite: true)
        try await s.events.insertScheduledEvent(Fixture.event(
            id: "gen", title: "Old", type: .workout, scheduledAt: at(2026, 3, 4, 7),
            recurrence: .weekly, templateId: first.workouts[0].id))
        try await s.events.insertScheduledEvent(Fixture.event(
            id: "mine", title: "Yoga", type: .workout, scheduledAt: at(2026, 3, 4, 18)))

        let second = try await regen.regenerateDetailed(profile: profile, language: .english, now: at(2026, 3, 4, 10))
        #expect(second.scheduleRebuilt)

        let events = try await s.events.allScheduledEvents()
        let templateIds = Set(try await s.workoutTemplates.allWorkoutTemplates().map(\.id))
            .union(try await s.mealTemplates.allMealTemplates().map(\.id))
        #expect(events.contains { $0.id == "mine" })                 // user event untouched
        #expect(!events.contains { $0.id == "gen" })                 // stale event replaced
        #expect(events.allSatisfy { $0.templateId == nil || templateIds.contains($0.templateId!) })   // nothing dangling
        #expect(!events.contains { $0.type == .sleep })              // no second sleep reminder
        let workouts = try await s.workoutTemplates.allWorkoutTemplates()
        #expect(workouts.first { $0.id == second.workouts[0].id }?.isFavorite == true)   // favorite carried over
    }

    @Test func mealTemplateGenerationIncludesCarbs() async throws {
        let stores = try StoreBackend.swiftData.makeStores()
        let language: AppLanguage = .english

        for starter in Catalog.foods {
            try await stores.foods.insertFood(starter.toFoodItem(language: language))
        }

        let profile = SetupEngine.createUserProfile(
            sex: "male", ageYears: 31, heightCm: 180, weightKg: 82.5,
            goal: "muscle_gain", activityLevel: "moderate",
            trainingDaysPerWeek: 4, trainingExperience: "intermediate",
            equipment: ["dumbbells", "barbell_rack", "pullup_bar", "bands"],
            dietType: "omnivore", mealCountPerDay: "4",
            exclusions: ["shellfish"], injuries: ["shoulder"],
            energyUnit: "kcal", weightUnit: "g"
        )

        let allFoods = try await stores.foods.allFoods()
        let catalogNameById = Dictionary(
            uniqueKeysWithValues: Catalog.foods.map { ($0.id, $0.name) }
        )

        let gen = MealTemplateGenerator(profile: profile, language: language)
        let results = gen.generateTemplates(
            availableFoods: allFoods, catalogNameById: catalogNameById,
            makeId: { UUID().uuidString }
        )

        #expect(!results.isEmpty, "Should generate at least one template")

        for result in results {
            let foodsById = Dictionary(allFoods.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            var totalCarbs = 0.0
            for item in result.items {
                if let food = foodsById[item.foodId] {
                    totalCarbs += food.carbsPerUnit * item.amount
                }
            }
            #expect(totalCarbs > 0, "Template '\(result.template.name)' should have carbs > 0")
        }
    }
}
