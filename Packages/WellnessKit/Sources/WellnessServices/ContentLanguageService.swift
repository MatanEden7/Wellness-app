import Foundation
import WellnessModels
import WellnessCatalog
import WellnessDomain
import WellnessPersistence

public struct ContentLanguageChange: Sendable {
    public let catalogRows: Int
    public let templates: Int
    public let events: Int
    public var isEmpty: Bool { catalogRows == 0 && templates == 0 && events == 0 }
}

public struct ContentLanguageService: Sendable {
    private let food: any FoodStore
    private let exercise: any ExerciseStore
    private let mealTemplate: any MealTemplateStore
    private let workoutTemplate: any WorkoutTemplateStore
    private let event: any ScheduledEventStore
    private let profile: any UserProfileStore
    private let regen: ContentRegenerationService

    public init(
        food: any FoodStore,
        exercise: any ExerciseStore,
        mealTemplate: any MealTemplateStore,
        workoutTemplate: any WorkoutTemplateStore,
        event: any ScheduledEventStore,
        profile: any UserProfileStore
    ) {
        self.food = food
        self.exercise = exercise
        self.mealTemplate = mealTemplate
        self.workoutTemplate = workoutTemplate
        self.event = event
        self.profile = profile
        self.regen = ContentRegenerationService(
            food: food, mealTemplate: mealTemplate,
            workoutTemplate: workoutTemplate, exercise: exercise, event: event
        )
    }

    public func switchTo(_ language: AppLanguage) async throws -> ContentLanguageChange {
        // Step 1: relanguage catalog rows
        let catalogRows = try await relanguageCatalog(language)

        // Step 2: regenerate templates
        var templates = 0
        if let p = try await profile.profile() {
            templates = try await regen.regenerate(profile: p, language: language)
        }

        // Step 3: retitle events
        let events = try await retitleEvents(language)

        return ContentLanguageChange(catalogRows: catalogRows, templates: templates, events: events)
    }

    private func relanguageCatalog(_ language: AppLanguage) async throws -> Int {
        let catalogFoods = Dictionary(uniqueKeysWithValues: Catalog.foods.map { ($0.id, $0) })
        let catalogExercises = Dictionary(uniqueKeysWithValues: Catalog.exercises.map { ($0.id, $0) })

        var changed = 0
        var tzameret: [String: TzameretFood]?
        var relabelled: [FoodItem] = []

        for var f in try await food.allFoods() where f.isStarter {
            if TzameretSource.isTzameret(foodId: f.id) {
                // Tzameret foods (L5): same rule, saved as one batch (~4,100 rows).
                if tzameret == nil {
                    tzameret = Dictionary(uniqueKeysWithValues: Catalog.tzameretFoods.map { ($0.id, $0) })
                }
                guard let tz = tzameret?[f.id],
                      f.name == tz.nameHe || f.name == tz.displayName(.english) else { continue }
                let newName = tz.displayName(language)
                if f.name == newName { continue }
                f.name = newName
                f.updatedAt = .now
                relabelled.append(f)
                continue
            }
            guard let starter = catalogFoods[f.id] else { continue }
            // Only relabel rows still carrying a catalog name. A name that
            // matches neither variant was renamed by the user; leave it (SET-6).
            guard f.name == starter.name || f.name == starter.nameHe else { continue }
            let newName = language == .hebrew ? starter.nameHe : starter.name
            if f.name == newName { continue }
            f.name = newName
            f.updatedAt = .now
            try await food.updateFood(f)
            changed += 1
        }

        try await food.updateFoods(relabelled)
        changed += relabelled.count

        for var e in try await exercise.allExercises() {
            guard let starter = catalogExercises[e.id] else { continue }
            guard e.name == starter.name || e.name == starter.nameHe else { continue }
            let newName = language == .hebrew ? starter.nameHe : starter.name
            let newMuscle = language == .hebrew ? starter.primaryMuscleHe : starter.primaryMuscle
            let newNotes = language == .hebrew ? starter.notesHe : starter.notes
            if e.name == newName && e.primaryMuscle == newMuscle { continue }
            e.name = newName
            e.primaryMuscle = newMuscle
            e.notes = newNotes
            try await exercise.updateExercise(e)
            changed += 1
        }

        return changed
    }

    private func retitleEvents(_ language: AppLanguage) async throws -> Int {
        let meals = Dictionary(
            uniqueKeysWithValues: (try await mealTemplate.allMealTemplates()).map { ($0.id, $0.name) }
        )
        let workouts = Dictionary(
            uniqueKeysWithValues: (try await workoutTemplate.allWorkoutTemplates()).map { ($0.id, $0.name) }
        )
        let labels = Self.ownLabels(language)

        var changed = 0
        for var ev in try await event.allScheduledEvents() {
            let pinned: String? = ev.templateId.flatMap { meals[$0] ?? workouts[$0] }
            // Sleep is keyed on its type, not its title; the remaining
            // untemplated labels are only touched while still a stock label.
            let next = pinned ?? (ev.type == .sleep ? labels["Sleep"] : labels[ev.title])
            guard let next, next != ev.title else { continue }
            ev.title = next
            try await event.updateScheduledEvent(ev)
            changed += 1
        }
        return changed
    }

    private static let labelPairs: [(en: String, he: String)] = [
        ("Sleep", "שינה"),
        ("Breakfast", "ארוחת בוקר"),
        ("Lunch", "ארוחת צהריים"),
        ("Dinner", "ארוחת ערב"),
        ("Snack", "חטיף"),
    ]

    private static func ownLabels(_ language: AppLanguage) -> [String: String] {
        var map: [String: String] = [:]
        for pair in labelPairs {
            if language == .hebrew {
                map[pair.en] = pair.he
                map[pair.he] = pair.he
            } else {
                map[pair.he] = pair.en
                map[pair.en] = pair.en
            }
        }
        return map
    }
}
