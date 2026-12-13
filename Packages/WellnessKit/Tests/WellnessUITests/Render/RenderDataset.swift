#if canImport(AppKit)
import Foundation
import Testing
import WellnessModels
import WellnessDomain
import WellnessPersistence
import WellnessStores
import WellnessTestSupport

enum RenderDatasetKind: String, CaseIterable, Sendable, CustomTestStringConvertible {
    case empty, populated
    var testDescription: String { rawValue }
}

/// The two fixed datasets the render suite runs every screen against, written into the
/// harness's in-memory SwiftData at `referenceNow` (10 March 2026, noon).
///
/// `.empty` is a profile and nothing else: every empty state. `.populated` has one of each
/// thing a screen can list, in the language under test (the app's content is generated in
/// the user's language, so the Hebrew run uses Hebrew names). The ids are constants so
/// `RenderRoutes` can point editor routes at rows that exist.
enum RenderDataset {
    static let foodId = "render-food-1"
    static let mealId = "render-meal-1"
    static let mealTemplateId = "render-meal-template-1"
    static let recipeId = "recipe-render-1"
    static let exerciseId = "render-exercise-1"
    static let workoutTemplateId = "render-workout-template-1"
    static let finishedSessionId = "render-session-finished"
    static let openSessionId = "render-session-open"

    /// A harness on `kind`'s data, with every feature store loaded the way the app's
    /// `loadAll()` does (plus the foods, templates, exercises and analytics ranges that the
    /// screens request themselves).
    ///
    /// Built once per dataset × language and shared by the suite: writing the populated data is
    /// most of a render case's cost, and a render only reads. (The suite is `.serialized`; a
    /// screen that started writing on appear would show up as a changed count in
    /// `datasetIsNotMutatedByRendering`.)
    @MainActor
    static func harness(_ kind: RenderDatasetKind, language: RenderLanguage) async throws -> StoreHarness {
        let key = "\(kind)-\(language)"
        if let cached = cache[key] { return cached }
        let h = try await build(kind, language: language)
        cache[key] = h
        return h
    }

    /// How many rows of each kind the store holds. A render must leave it unchanged.
    @MainActor
    static func fingerprint(_ h: StoreHarness) async throws -> [Int] {
        let d = h.data
        return [
            try await d.allFoods().count, try await d.allMeals().count,
            try await d.allMealTemplates().count, try await d.allExercises().count,
            try await d.allWorkoutTemplates().count, try await d.allWorkoutSessions().count,
            try await d.allSleepEntries().count, try await d.allBodyWeightEntries().count,
            try await d.allScheduledEvents().count, try await d.allEventOccurrences().count,
            try await d.profile() == nil ? 0 : 1,
            try await d.allFastingSessions().count, try await d.allBodyMeasurements().count,
        ]
    }

    @MainActor private static var cache: [String: StoreHarness] = [:]

    @MainActor
    private static func build(_ kind: RenderDatasetKind, language: RenderLanguage) async throws -> StoreHarness {
        let h = try StoreHarness(now: referenceNow, language: language.appLanguage)
        try await h.data.saveProfile(Fixture.profile())
        if kind == .populated { try await populate(h.data, hebrew: language == .hebrew) }
        await h.profile.load()
        await h.meals.load()
        await h.meals.loadFoods()
        await h.meals.loadTemplates()
        await h.workouts.load()
        await h.workouts.loadExercises()
        await h.sleep.load()
        await h.calendar.load()
        await h.fasting.load()
        await h.measurements.load()
        await h.analytics.load(range: at(2026, 2, 8, 0)...at(2026, 3, 10, 23, 59))
        return h
    }

    private static func populate(_ data: SwiftDataStore, hebrew: Bool) async throws {
        func name(_ he: String, _ en: String) -> String { hebrew ? he : en }
        let today = Fixture.referenceDay

        // Foods
        let rice = Fixture.food(id: foodId, name: name("אורז לבן", "White rice"), category: .grains)
        let chicken = Fixture.food(
            id: "render-food-2", name: name("חזה עוף", "Chicken breast"), kcal: 165, protein: 31,
            carbs: 0, fat: 3.6, category: .protein)
        let oats = Fixture.food(
            id: "render-food-3", name: name("שיבולת שועל", "Oats"), kcal: 389, protein: 17, carbs: 66,
            fat: 7, category: .grains)
        for food in [rice, chicken, oats] { try await data.insertFood(food) }

        // A meal today with items, and one yesterday
        try await data.insertMeal(Fixture.meal(
            id: mealId, date: today, name: name("ארוחת צהריים", "Lunch"), loggedAt: referenceNow,
            items: [
                Fixture.mealItem(id: "render-mi-1", mealId: mealId, foodId: foodId, amount: 150, kcal: 195, protein: 4.5, carbs: 42, fat: 0.8),
                Fixture.mealItem(id: "render-mi-2", mealId: mealId, foodId: "render-food-2", amount: 120, kcal: 198, protein: 37, carbs: 0, fat: 4.3),
            ]))
        try await data.insertMeal(Fixture.meal(
            id: "render-meal-2", date: dateInt(2026, 3, 9), name: name("ארוחת בוקר", "Breakfast"),
            createdAt: at(2026, 3, 9, 8), updatedAt: at(2026, 3, 9, 8), loggedAt: at(2026, 3, 9, 8),
            items: [Fixture.mealItem(id: "render-mi-3", mealId: "render-meal-2", foodId: "render-food-3", amount: 80, kcal: 311, protein: 13.6, carbs: 52.8, fat: 5.6)]))

        // A meal template
        try await data.insertMealTemplate(Fixture.mealTemplate(
            id: mealTemplateId, name: name("דייסה עם עוף", "Oats and chicken"), isFavorite: true, slot: .breakfast,
            items: [
                Fixture.mealTemplateItem(id: "render-mti-1", templateId: mealTemplateId, foodId: "render-food-3", amount: 80),
                Fixture.mealTemplateItem(id: "render-mti-2", templateId: mealTemplateId, foodId: "render-food-2", amount: 100),
            ]))

        // A recipe (L11): its food and its ingredient rows, weighed after cooking
        let recipe = Recipe(
            id: recipeId, name: name("שקשוקה", "Shakshuka"), components: [
                RecipeComponent(id: "render-rc-1", foodId: "render-food-2", amount: 2),
                RecipeComponent(id: "render-rc-2", foodId: foodId, amount: 3),
            ], servings: 4, cookedGrams: 800, createdAt: referenceNow, updatedAt: referenceNow)
        try await data.insertFood(FoodNutritionMath.recipeFood(
            recipe, foods: [foodId: rice, "render-food-2": chicken, "render-food-3": oats]))
        try await data.insertMealTemplate(RecipeCodec.template(for: recipe))

        // Exercises and a workout template
        let squat = Fixture.exercise(id: exerciseId, name: name("סקוואט", "Squat"), primaryMuscle: "legs")
        let press = Fixture.exercise(id: "render-exercise-2", name: name("לחיצת חזה", "Bench press"), primaryMuscle: "chest")
        for exercise in [squat, press] { try await data.insertExercise(exercise) }
        try await data.insertWorkoutTemplate(Fixture.workoutTemplate(
            id: workoutTemplateId, name: name("אימון רגליים וחזה", "Legs and chest"), isFavorite: true,
            exercises: [
                Fixture.templateExercise(id: "render-te-1", templateId: workoutTemplateId, exerciseId: exerciseId, orderIndex: 0, sets: 3, reps: 8, weight: 80, restSeconds: 90),
                Fixture.templateExercise(id: "render-te-2", templateId: workoutTemplateId, exerciseId: "render-exercise-2", orderIndex: 1, sets: 3, reps: 10, weight: 60, restSeconds: 90),
            ]))

        // A finished session (with sets) the day before, and an open one for the session screen
        try await data.insertWorkoutSession(Fixture.session(
            id: finishedSessionId, templateId: workoutTemplateId, startedAt: at(2026, 3, 9, 18),
            endedAt: at(2026, 3, 9, 19), sets: [
                Fixture.setEntry(id: "render-se-1", sessionId: finishedSessionId, exerciseId: exerciseId, orderIndex: 0, reps: 8, weight: 80),
                Fixture.setEntry(id: "render-se-2", sessionId: finishedSessionId, exerciseId: exerciseId, orderIndex: 1, reps: 8, weight: 80),
                Fixture.setEntry(id: "render-se-3", sessionId: finishedSessionId, exerciseId: "render-exercise-2", orderIndex: 2, reps: 10, weight: 60),
            ]))
        try await data.insertWorkoutSession(Fixture.session(
            id: openSessionId, templateId: workoutTemplateId, startedAt: at(2026, 3, 10, 11, 30), sets: [
                Fixture.setEntry(id: "render-se-4", sessionId: openSessionId, exerciseId: exerciseId, orderIndex: 0, reps: 8, weight: 82.5),
            ]))

        // Sleep: three completed nights and one open
        for (day, quality) in [(7, 3), (8, 4), (9, 5)] {
            try await data.insertSleepEntry(Fixture.sleep(
                id: "render-sleep-\(day)", startedAt: at(2026, 3, day, 23), endedAt: at(2026, 3, day + 1, 7), quality: quality))
        }
        try await data.insertSleepEntry(Fixture.sleep(id: "render-sleep-open", startedAt: at(2026, 3, 10, 11)))

        // Body weight
        for (day, kg) in [(1, 81.0), (5, 80.5), (9, 80.0)] {
            try await data.insertBodyWeightEntry(Fixture.bodyWeight(id: "render-bw-\(day)", recordedAt: at(2026, 3, day, 7), kg: kg))
        }

        // Fasting (Pro): two finished fasts and one running since 04:00
        try await data.saveFastingSession(FastingSession(
            id: "render-fast-1", startedAt: at(2026, 3, 8, 20), targetMinutes: 960, preset: .sixteenEight,
            endedAt: at(2026, 3, 9, 12, 30), updatedAt: at(2026, 3, 9, 12, 30)))
        try await data.saveFastingSession(FastingSession(
            id: "render-fast-2", startedAt: at(2026, 3, 9, 21), targetMinutes: 1080, preset: .eighteenSix,
            endedAt: at(2026, 3, 10, 2), updatedAt: at(2026, 3, 10, 2)))
        try await data.saveFastingSession(FastingSession(
            id: "render-fast-open", startedAt: at(2026, 3, 10, 4), targetMinutes: 840, preset: .custom,
            updatedAt: at(2026, 3, 10, 4)))

        // Body measurements (Pro): three sessions; the last lists a photo that is not on this device
        for (day, waist, arm) in [(1, 84.5, 34.0), (5, 83.0, 34.5), (9, 82.2, 35.0)] {
            try await data.saveBodyMeasurement(BodyMeasurementEntry(
                id: "render-bm-\(day)", recordedAt: at(2026, 3, day, 8), waistCm: waist, chestCm: 100,
                hipsCm: 98, armCm: arm, thighCm: 57, note: day == 9 ? name("אחרי ריצה", "After a run") : nil,
                photoIds: day == 9 ? ["7C0D3B8E-0000-4000-8000-0000000000AA"] : [],
                updatedAt: at(2026, 3, day, 8)))
        }

        // Calendar: one-off, daily and weekly events, one occurrence completed
        try await data.insertScheduledEvent(Fixture.event(
            id: "render-ev-oneoff", title: name("ארוחת ערב", "Dinner"), type: .meal, scheduledAt: at(2026, 3, 10, 19)))
        try await data.insertScheduledEvent(Fixture.event(
            id: "render-ev-daily", title: name("ארוחת בוקר", "Breakfast"), type: .meal,
            scheduledAt: at(2026, 3, 1, 8), recurrence: .daily))
        try await data.insertScheduledEvent(Fixture.event(
            id: "render-ev-weekly", title: name("אימון", "Workout"), type: .workout,
            scheduledAt: at(2026, 3, 2, 18), recurrence: .weekly, recurrenceDays: [2, 4], templateId: workoutTemplateId))
        try await data.upsertEventOccurrence(Fixture.occurrence(
            eventId: "render-ev-daily", date: LocalDate(year: 2026, month: 3, day: 10), status: .completed))
    }
}
#endif
