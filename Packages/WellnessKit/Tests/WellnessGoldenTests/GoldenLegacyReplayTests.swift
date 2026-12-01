import Testing
import Foundation
import WellnessCatalog
import WellnessModels
import WellnessPersistence
import WellnessServices
import WellnessTestSupport

// export_roundtrip.json is a real v1.4.0 backup from the retired Flutter app, and
// content_language_switch.json records what switching the content language does to a
// seeded catalog. Both replay against real (in-memory SwiftData) stores.

private func goldenObject(_ name: String) throws -> [String: Any] {
    let data = try Data(contentsOf: goldenURL(name))
    return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
}

@Suite("Golden corpus — legacy Flutter backup")
struct GoldenLegacyBackupTests {

    private func payload() throws -> (json: Data, data: [String: Any]) {
        let exported = try #require(try goldenObject("export_roundtrip")["exportPayload"] as? [String: Any])
        let data = try #require(exported["data"] as? [String: Any])
        return (try JSONSerialization.data(withJSONObject: exported), data)
    }

    @Test("a v1.4.0 backup from the Flutter app still imports, with every row")
    func legacyBackupImportsEveryRow() async throws {
        let (json, data) = try payload()
        let stores = try StoreBackend.swiftData.makeStores()
        let service = stores.backupService()

        try await service.importFromJSON(json)

        // The file's own `collectionCounts` is empty, so the expectation is the length
        // of each array in the payload.
        func rows(_ key: String) -> Int { (data[key] as? [Any])?.count ?? 0 }
        let counts = try await service.rowCounts()
        #expect(counts.foods == rows("foods") && counts.foods == 235)
        #expect(counts.exercises == rows("exercises") && counts.exercises == 115)
        #expect(counts.meals == rows("meals") && counts.meals == 1)
        #expect(counts.mealItems == rows("mealItems") && counts.mealItems == 1)
        #expect(counts.mealTemplates == rows("mealTemplates") && counts.mealTemplates == 8)
        #expect(counts.mealTemplateItems == rows("mealTemplateItems") && counts.mealTemplateItems == 33)
        #expect(counts.workoutTemplates == rows("workoutTemplates") && counts.workoutTemplates == 9)
        #expect(counts.templateExercises == rows("templateExercises") && counts.templateExercises == 43)
        #expect(counts.workoutSessions == 0 && counts.setEntries == 0)
        #expect(counts.sleepEntries == 0 && counts.bodyWeightEntries == 0)
        #expect(counts.scheduledEvents == 0 && counts.eventOccurrences == 0)
        #expect(!counts.hasProfile, "the backup's profile is null")
    }

    @Test("the imported content is the backup's: a food, the logged meal with its item, a template")
    func legacyBackupContent() async throws {
        let (json, _) = try payload()
        let stores = try StoreBackend.swiftData.makeStores()
        try await stores.backupService().importFromJSON(json)

        let chicken = try #require(try await stores.foods.food(byId: "1"))
        #expect(chicken.name == "Chicken Breast")
        #expect(chicken.unit == "100g")
        #expect(chicken.kcalPerUnit == 165 && chicken.proteinPerUnit == 31)
        #expect(chicken.fatPerUnit == 3.6 && chicken.carbsPerUnit == 0)
        #expect(chicken.tags == [.meat])
        #expect(chicken.category == .protein)
        #expect(chicken.isStarter)

        let meal = try #require(try await stores.meals.allMeals().first)
        #expect(meal.id == "test-meal-001")
        #expect(meal.name == "Test Breakfast")
        #expect(meal.date == 20_260_101)
        #expect(meal.createdAt == at(2026, 1, 1, 0, 0, zone: TestZones.utc))
        let item = try #require(try await stores.meals.mealItems(byMealId: meal.id).first)
        #expect(item.foodId == "1" && item.amount == 1.5 && item.kcal == 200)
        #expect(item.protein == 30 && item.carbs == 10 && item.fat == 5)

        let template = try #require(try await stores.workoutTemplates.workoutTemplate(byId: "builtin-workout-1"))
        #expect(template.name == "Full-Body Beginner")
        #expect(template.origin == .builtin)
        let rows = try await stores.workoutTemplates.templateExercises(byTemplateId: template.id)
        let first = try #require(rows.first { $0.orderIndex == 0 })
        #expect(first.exerciseId == "8" && first.defaultSets == 3 && first.defaultReps == 10)
    }

    @Test("the legacy backup's zone-less timestamps keep their date")
    func legacyTimestampsWithoutZoneAreKept() async throws {
        // Flutter wrote "2026-01-01T00:00:00.000000" with no zone designator.
        let (json, _) = try payload()
        let stores = try StoreBackend.swiftData.makeStores()
        try await stores.backupService().importFromJSON(json)

        let chicken = try #require(try await stores.foods.food(byId: "1"))
        let expected = at(2026, 1, 1, 0, 0, zone: TestZones.utc)
        withKnownIssue("BackupService.date() parses with ISO8601DateFormatter, which needs a zone: a zone-less Flutter timestamp falls back to the time of the import, so every legacy food's createdAt is lost") {
            #expect(abs(chicken.createdAt.timeIntervalSince(expected)) < 86_400)
        }
    }
}

// MARK: - content_language_switch

private func languageOf(_ key: String) -> AppLanguage { key == "he" ? .hebrew : .english }

/// Seeds the catalog and one profile's generated templates in `startLanguage`, switches
/// to `endLanguage`, and records what changed.
private func languageSwitchEntry(from input: [String: Any], profile: UserProfile) async throws -> [String: Any] {
    let start = languageOf(input["startLanguage"] as! String)
    let end = languageOf(input["endLanguage"] as! String)
    let stores = try StoreBackend.swiftData.makeStores()

    for food in Catalog.foods { try await stores.foods.insertFood(food.toFoodItem(language: start)) }
    for exercise in Catalog.exercises {
        try await stores.exercises.insertExercise(exercise.toExercise(language: start))
    }
    try await stores.profile.saveProfile(profile)
    try await ContentRegenerationService(
        food: stores.foods, mealTemplate: stores.mealTemplates,
        workoutTemplate: stores.workoutTemplates, exercise: stores.exercises, event: stores.events
    ).regenerate(profile: profile, language: start, now: referenceNow)

    func exercises() async throws -> [[String: Any]] {
        try await stores.exercises.allExercises().map {
            ["id": $0.id, "name": $0.name, "primaryMuscle": $0.primaryMuscle ?? ""]
        }
    }
    func foods() async throws -> [[String: Any]] {
        try await stores.foods.allFoods().map {
            ["id": $0.id, "name": $0.name, "unit": $0.unit]
        }
    }
    func templateNames() async throws -> (meals: [String], workouts: [String]) {
        (try await stores.mealTemplates.allMealTemplates().map(\.name),
         try await stores.workoutTemplates.allWorkoutTemplates().map(\.name))
    }

    let exercisesBefore = try await exercises()
    let foodsBefore = try await foods()
    let templatesBefore = try await templateNames()

    let change = try await ContentLanguageService(
        food: stores.foods, exercise: stores.exercises, mealTemplate: stores.mealTemplates,
        workoutTemplate: stores.workoutTemplates, event: stores.events, profile: stores.profile
    ).switchTo(end)
    let templatesAfter = try await templateNames()

    var out = input
    out["catalogRowsChanged"] = change.catalogRows
    out["exercisesBefore"] = exercisesBefore
    out["exercisesAfter"] = try await exercises()
    out["foodsBefore"] = foodsBefore
    out["foodsAfter"] = try await foods()
    out["mealTemplatesGenerated"] = templatesBefore.meals.count
    out["workoutTemplatesGenerated"] = templatesBefore.workouts.count
    out["mealTemplateNames"] = templatesAfter.meals
    out["workoutTemplateNames"] = templatesAfter.workouts
    return out
}

func recomputedLanguageSwitchEntries() async throws -> [[String: Any]] {
    let profile = try #require(try goldenProfiles()["young_male_muscle_bw3"])
    var entries: [[String: Any]] = []
    for input in try loadGolden("content_language_switch") {
        entries.append(try await languageSwitchEntry(from: input, profile: profile))
    }
    return entries
}

/// Rows are compared by id and names by value, so the replay does not depend on how a
/// store orders what it returns.
private func sortedLikeTheReplay(_ entry: [String: Any]) -> [String: Any] {
    var out = entry
    for key in ["exercisesBefore", "exercisesAfter", "foodsBefore", "foodsAfter"] {
        out[key] = (entry[key] as! [[String: Any]]).sorted { ($0["id"] as! String) < ($1["id"] as! String) }
    }
    for key in ["mealTemplateNames", "workoutTemplateNames"] {
        out[key] = (entry[key] as! [String]).sorted()
    }
    return out
}

@Suite("Golden corpus — content language switch")
struct GoldenLanguageSwitchTests {

    @Test func goldenContentLanguageSwitchReplays() async throws {
        let golden = try loadGolden("content_language_switch")
        #expect(golden.count == 2)
        let actual = try await recomputedLanguageSwitchEntries()
        var bad: [String] = []
        for (g, a) in zip(golden, actual) {
            let expected = sortedLikeTheReplay(g)
            bad += fieldDivergences(
                golden: expected,
                actual: try normalized(sortedLikeTheReplay(a)) as! [String: Any],
                label: "\(g["startLanguage"]!)->\(g["endLanguage"]!)")
        }
        #expect(bad.isEmpty, "content_language_switch: \(bad.count) fields diverged, e.g. \(bad.prefix(3))")
    }

    @Test("the number of catalog rows a language switch renames is every food and exercise")
    func goldenCatalogRowsChanged() async throws {
        // Catalog rows only: regenerated templates and events are counted separately in
        // `ContentLanguageChange` (the Flutter export folded all three into one number).
        #expect(Catalog.foods.count + Catalog.exercises.count == 350)
        let golden = try loadGolden("content_language_switch")
        #expect(golden.count == 2)
        for entry in golden {
            #expect(entry["catalogRowsChanged"] as? Int == 350)
        }
    }
}
