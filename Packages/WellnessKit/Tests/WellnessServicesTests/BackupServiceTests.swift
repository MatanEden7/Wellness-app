import Testing
import Foundation
import SwiftData
import WellnessModels
import WellnessDomain
import WellnessTestSupport
@testable import WellnessPersistence
@testable import WellnessServices

// Regressions for the backup/preferences audit (BAK-1…6, DOM-8, SYNC-6, SEC-2, GAP-1)
// and backup completeness (occurrences, slot, kind).

private func makeService(
    _ store: SwiftDataStore, prefs: Preferences? = nil
) -> BackupService {
    BackupService(
        food: store, meal: store, mealTemplate: store, exercise: store,
        workoutTemplate: store, workoutSession: store, sleep: store,
        bodyWeight: store, event: store, profile: store,
        occurrence: store, prefs: prefs, water: store, fasting: store, measurements: store)
}

private func newStore() throws -> (SwiftDataStore, ModelContainer) {
    let container = try WellnessContainer.create(inMemory: true)
    return (SwiftDataStore(modelContainer: container), container)
}

private func json(_ object: Any) throws -> Data {
    try JSONSerialization.data(withJSONObject: object)
}

/// 2026-05-28 in UTC, with a fractional second so precision loss would show.
private let fixedNow = Date(timeIntervalSince1970: 1_780_000_000)
private let t0 = Date(timeIntervalSince1970: 1_780_000_000.5)

private func event(_ id: String) -> ScheduledEvent {
    Fixture.event(id: id, title: id, type: .workout, scheduledAt: fixedNow)
}

// MARK: - BAK-1 / BAK-2 / BAK-3

@Suite("Backup import")
struct BackupImportTests {

    @Test("non-backup JSON throws instead of crashing")
    func invalidFormat() async throws {
        let (store, _) = try newStore()
        let service = makeService(store)
        for bad in [Data("not json".utf8), try json([1, 2, 3]), try json(["data": 5]), try json(["foo": "bar"])] {
            await #expect(throws: BackupError.invalidFormat) { try await service.importFromJSON(bad) }
        }
    }

    @Test("a backup from a newer major version is refused")
    func newerVersion() async throws {
        let (store, _) = try newStore()
        await #expect(throws: BackupError.unsupportedVersion("9.0.0")) {
            try await makeService(store).importFromJSON(try json(["version": "9.0.0", "data": [String: Any]()]))
        }
    }

    @Test("a backup without a calendar leaves existing events alone")
    func missingEventsKeyKeepsCalendar() async throws {
        let (store, _) = try newStore()
        try await store.insertScheduledEvent(event("keep-me"))
        let old = try json(["version": "1.1.0", "data": ["foods": [[String: Any]]()]])   // pre-1.2.0: no events key
        try await makeService(store).importFromJSON(old)
        #expect(try await store.allScheduledEvents().map(\.id) == ["keep-me"])
    }

    @Test("a backup WITH a calendar replaces it, via tombstones rather than hard deletes")
    func eventsReplacedWithTombstones() async throws {
        let (store, container) = try newStore()
        try await store.insertScheduledEvent(event("gone"))
        try await store.insertScheduledEvent(event("stays"))
        let backup = try json(["version": "1.5.0", "data": ["scheduledEvents": [[
            "id": "stays", "title": "stays", "type": "workout",
            "scheduledAt": "2026-06-01T10:00:00Z", "status": "planned", "recurrenceType": "none",
        ]]]])
        try await makeService(store).importFromJSON(backup)

        #expect(try await store.allScheduledEvents().map(\.id) == ["stays"])
        // "gone" still exists as a tombstone: the deletion can propagate (SYNC-6).
        let rows = try ModelContext(container).fetch(FetchDescriptor<SDScheduledEvent>())
        let gone = try #require(rows.first { $0.uid == "gone" })
        #expect(gone.syncDeletedAt != nil)
    }

    @Test("a bad profile aborts the import before anything is written")
    func badProfileWritesNothing() async throws {
        let (store, _) = try newStore()
        try await store.insertScheduledEvent(event("existing"))
        let backup = try json(["version": "1.5.0", "data": [
            "foods": [["id": "f1", "name": "Rice"]],
            "scheduledEvents": [[String: Any]](),
            "profile": "{ this is not json",
        ] as [String: Any]])
        await #expect(throws: (any Error).self) { try await makeService(store).importFromJSON(backup) }
        #expect(try await store.allFoods().isEmpty)                                // nothing half-restored
        #expect(try await store.allScheduledEvents().map(\.id) == ["existing"])    // calendar untouched
    }

    @Test("an old profile missing newer fields still decodes (DOM-8)")
    func tolerantProfile() throws {
        let p = try JSONDecoder().decode(UserProfile.self, from: Data(#"{"sex":"female","ageYears":41}"#.utf8))
        #expect(p.sex == "female")
        #expect(p.ageYears == 41)
        #expect(p.dietType == "omnivore")
        #expect(p.equipment.isEmpty)
        // And unknown extra keys from a newer app are ignored.
        _ = try JSONDecoder().decode(UserProfile.self, from: Data(#"{"sex":"male","futureField":1}"#.utf8))
    }

    @Test("favorites survive an export/import round trip (BAK-4)")
    func favoritesRoundTrip() async throws {
        let (source, _) = try newStore()
        try await source.insertMealTemplate(MealTemplate(id: "mt", name: "Fav meal", isFavorite: true))
        try await source.insertWorkoutTemplate(WorkoutTemplate(id: "wt", name: "Fav workout", isFavorite: true))
        let data = try await makeService(source).exportToJSON()

        let (target, _) = try newStore()
        // Existing, un-favorited copies get overwritten by the restore.
        try await target.insertMealTemplate(MealTemplate(id: "mt", name: "x"))
        try await makeService(target).importFromJSON(data)
        #expect(try await target.mealTemplate(byId: "mt")?.isFavorite == true)
        #expect(try await target.workoutTemplate(byId: "wt")?.isFavorite == true)
    }

    @Test("timestamps keep sub-second precision through a round trip (BAK-6)")
    func fractionalSeconds() async throws {
        let (source, _) = try newStore()
        let logged = Date(timeIntervalSince1970: 1_780_000_000.375)
        try await source.insertMeal(Meal(id: "m", date: 20260601, name: "x", createdAt: logged, loggedAt: logged))
        let data = try await makeService(source).exportToJSON()
        let (target, _) = try newStore()
        try await makeService(target).importFromJSON(data)
        let meal = try #require(try await target.allMeals().first)
        #expect(abs(meal.loggedAt!.timeIntervalSince(logged)) < 0.001)
    }
}

// MARK: - SEC-2: export file

@Suite("Backup export file")
struct BackupExportFileTests {
    @Test("written under a dated name, readable back, and removable")
    func exportFile() async throws {
        let (store, _) = try newStore()
        try await store.insertFood(FoodItem(id: "f", name: "Rice", unit: "100g",
                                            kcalPerUnit: 1, proteinPerUnit: 1, carbsPerUnit: 1, fatPerUnit: 1))
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TestZones.utc
        let dir = URL.temporaryDirectory.appending(path: "export-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let url = try await makeService(store).exportToTemporaryFile(directory: dir, now: fixedNow, calendar: utc)
        #expect(url.lastPathComponent == "wellness-backup-2026-05-28.json")
        #expect(try Data(contentsOf: url).isEmpty == false)

        BackupService.removeExportFile(url)
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }
}

@Suite("Backup completeness")
struct BackupCompletenessTests {
    @Test("barcode on a food and a quick-add item survive a round trip")
    func barcodeAndQuickAddRoundTrip() async throws {
        let src = try newStore().0
        try await src.insertFood(FoodItem(id: "milk", name: "Milk", unit: "100g", kcalPerUnit: 60,
                                          proteinPerUnit: 3.3, carbsPerUnit: 4.7, fatPerUnit: 3,
                                          createdAt: t0, updatedAt: t0, barcode: "7290004131074"))
        try await src.insertMeal(Meal(id: "m", date: 20260601, name: "Lunch", createdAt: t0, updatedAt: t0, loggedAt: t0))
        let quick = MealItem(id: "q", mealId: "m", foodId: MealItem.quickAddFoodId, amount: 1,
                             kcal: 450, protein: 20, carbs: 50, fat: 15, quickName: "פלאפל")
        try await src.insertMealItem(quick)

        let data = try await makeService(src).exportToJSON()
        let dst = try newStore().0
        try await makeService(dst).importFromJSON(data)

        #expect(try await dst.food(byBarcode: "7290004131074")?.id == "milk")
        let items = try await dst.mealItems(byMealId: "m")
        #expect(items == [quick])
        #expect(items.first?.isQuickAdd == true)
    }

    @Test("a recipe (its food and ingredient rows) survives a round trip (L11)")
    func recipeRoundTrip() async throws {
        let src = try newStore().0
        let rice = FoodItem(id: "rice", name: "Rice", unit: "100g", kcalPerUnit: 130,
                            proteinPerUnit: 2.7, carbsPerUnit: 28, fatPerUnit: 0.3, createdAt: t0, updatedAt: t0)
        let lentils = FoodItem(id: "lentils", name: "Lentils", unit: "100g", kcalPerUnit: 116,
                               proteinPerUnit: 9, carbsPerUnit: 20, fatPerUnit: 0.4, createdAt: t0, updatedAt: t0)
        try await src.insertFood(rice)
        try await src.insertFood(lentils)
        let recipe = Recipe(id: "recipe-m", name: "מג׳דרה", components: [
            RecipeComponent(id: "c1", foodId: "rice", amount: 2),
            RecipeComponent(id: "c2", foodId: "lentils", amount: 2.5),
        ], servings: 5, cookedGrams: 1200, createdAt: t0, updatedAt: t0)
        let foods = ["rice": rice, "lentils": lentils]
        try await src.insertFood(FoodNutritionMath.recipeFood(recipe, foods: foods))
        try await src.insertMealTemplate(RecipeCodec.template(for: recipe))

        let data = try await makeService(src).exportToJSON()
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(root["version"] as? String == BackupService.currentVersion)
        let dst = try newStore().0
        try await makeService(dst).importFromJSON(data)

        let restored = try #require(try await dst.mealTemplate(byId: "recipe-m"))
        let food = try await dst.allFoods().first { $0.id == "recipe-m" }
        #expect(food?.servingKind == .per100g)
        #expect(RecipeCodec.recipe(from: restored, food: food) == RecipeCodec.canonical(recipe))
    }

    @Test("water days survive a round trip; restoring a day replaces it, other days stay")
    func waterRoundTrip() async throws {
        let src = try newStore().0
        let d1 = LocalDate(year: 2026, month: 6, day: 1), d2 = LocalDate(year: 2026, month: 6, day: 2)
        let w1 = WaterDay(date: d1, glasses: 6, glassMl: 300, updatedAt: t0)
        let w2 = WaterDay(date: d2, glasses: 2, updatedAt: t0)
        try await src.saveWaterDay(w1)
        try await src.saveWaterDay(w2)

        let data = try await makeService(src).exportToJSON()
        let dst = try newStore().0
        let d3 = LocalDate(year: 2026, month: 6, day: 3)
        try await dst.saveWaterDay(WaterDay(date: d1, glasses: 1, updatedAt: t0))
        try await dst.saveWaterDay(WaterDay(date: d3, glasses: 4, updatedAt: t0))
        try await makeService(dst).importFromJSON(data)

        #expect(try await dst.waterDay(on: d1) == w1)
        #expect(try await dst.waterDay(on: d2) == w2)
        #expect(try await dst.waterDay(on: d3)?.glasses == 4)
        #expect(try await makeService(dst).rowCounts().waterDays == 3)
    }

    @Test("a backup from before water (no waterDays list) imports and leaves water alone")
    func preWaterBackup() async throws {
        let dst = try newStore().0
        let d1 = LocalDate(year: 2026, month: 6, day: 1)
        try await dst.saveWaterDay(WaterDay(date: d1, glasses: 3, updatedAt: t0))
        try await makeService(dst).importFromJSON(try json(["version": "1.7.0", "data": [String: Any]()]))
        #expect(try await dst.waterDay(on: d1)?.glasses == 3)
    }

    @Test("a full round trip preserves content, not just counts")
    func fullContentRoundTrip() async throws {
        let src = try newStore().0
        try await src.insertFood(FoodItem(id: "f", name: "Rice", unit: "100g", kcalPerUnit: 130,
                                          proteinPerUnit: 2.7, carbsPerUnit: 28, fatPerUnit: 0.3,
                                          tags: [], category: .grains, createdAt: t0, updatedAt: t0))
        let mt = MealTemplate(id: "mt", name: "Lunch: bowl", description: "d", origin: .generated,
                              isFavorite: true, createdAt: t0, updatedAt: t0,
                              items: [MealTemplateItem(id: "mti", templateId: "mt", foodId: "f", amount: 1.5)],
                              slot: .lunch)
        try await src.insertMealTemplate(mt)
        let wt = WorkoutTemplate(id: "wt", name: "Physio", notes: "n", origin: .generated, customRest: true,
                                 isFavorite: true,
                                 exercises: [TemplateExercise(id: "te", templateId: "wt", exerciseId: "e", orderIndex: 2,
                                                              defaultSets: 4, defaultReps: 12, defaultWeight: 7.5,
                                                              defaultRestSeconds: 45, isRest: false)],
                                 kind: .physio)
        try await src.insertWorkoutTemplate(wt)
        let session = WorkoutSession(id: "s", templateId: "wt", startedAt: t0, endedAt: t0.addingTimeInterval(3600),
                                     note: "good", sourceEventId: "ev",
                                     sets: [SetEntry(id: "se", sessionId: "s", exerciseId: "e", orderIndex: 1,
                                                     reps: 10, weight: 20, restSeconds: 60)])
        try await src.insertWorkoutSession(session)
        try await src.insertSetEntry(session.sets[0])
        let sleep = SleepEntry(id: "sl", startedAt: t0, endedAt: t0.addingTimeInterval(28_800), quality: 4, note: "ok")
        try await src.insertSleepEntry(sleep)
        let bw = BodyWeightEntry(id: "bw", recordedAt: t0, kg: 81.4, note: "morning")
        try await src.insertBodyWeightEntry(bw)
        let event = ScheduledEvent(id: "ev", title: "Run", description: "easy", type: .workout, scheduledAt: t0,
                                   recurrenceType: .weekly, recurrenceDays: [2, 4], templateId: "wt")
        try await src.insertScheduledEvent(event)
        let occ1 = EventOccurrence(eventId: "ev", date: LocalDate(year: 2026, month: 6, day: 2), status: .completed, linkedLogId: "s")
        let occ2 = EventOccurrence(eventId: "ev", date: LocalDate(year: 2026, month: 6, day: 4), status: .skipped)
        try await src.upsertEventOccurrence(occ1)
        try await src.upsertEventOccurrence(occ2)

        let prefs = Preferences(defaults: TestDefaults.make())
        prefs.calorieOverride = 2222
        prefs.defaultRestTimeSeconds = 95

        let data = try await makeService(src, prefs: prefs).exportToJSON()

        let dst = try newStore().0
        let dstPrefs = Preferences(defaults: TestDefaults.make())
        try await makeService(dst, prefs: dstPrefs).importFromJSON(data)

        let gotMT = try #require(try await dst.allMealTemplates().first)
        #expect(gotMT == mt)
        #expect(gotMT.slot == .lunch)
        let gotWT = try #require(try await dst.allWorkoutTemplates().first)
        #expect(gotWT == wt)
        #expect(gotWT.kind == .physio)
        #expect(try await dst.allWorkoutSessions() == [session])
        #expect(try await dst.allSleepEntries() == [sleep])
        #expect(try await dst.allBodyWeightEntries() == [bw])
        #expect(try await dst.allScheduledEvents() == [event])
        let occs = try await dst.allEventOccurrences().sorted { $0.id < $1.id }
        #expect(occs == [occ1, occ2])
        #expect(dstPrefs.calorieOverride == 2222)
        #expect(dstPrefs.defaultRestTimeSeconds == 95)

        // Counts agree too, including the new occurrence row count.
        let before = try await makeService(src, prefs: prefs).rowCounts()
        let after = try await makeService(dst, prefs: dstPrefs).rowCounts()
        #expect(before == after)
        #expect(after.eventOccurrences == 2)
    }

    @Test("restoring a backup replaces occurrences; a backup without them leaves history alone")
    func occurrenceReplacement() async throws {
        let dst = try newStore().0
        let stale = EventOccurrence(eventId: "old", date: LocalDate(year: 2026, month: 1, day: 1), status: .completed)
        try await dst.upsertEventOccurrence(stale)

        // Pre-1.6 backup has no eventOccurrences key: existing per-day history survives.
        let old = try JSONSerialization.data(withJSONObject: ["version": "1.5.0", "data": ["foods": [[String: Any]]()]])
        try await makeService(dst).importFromJSON(old)
        #expect(try await dst.allEventOccurrences() == [stale])

        // A backup that carries an (empty) list is authoritative.
        let empty = try JSONSerialization.data(withJSONObject: ["version": "1.6.0", "data": ["eventOccurrences": [[String: Any]]()]])
        try await makeService(dst).importFromJSON(empty)
        #expect(try await dst.allEventOccurrences().isEmpty)
    }
}

// MARK: - Round trip across stores

@Test func backupRoundTrip() async throws {
    let stores = try StoreBackend.swiftData.makeStores()

    let food = Fixture.food(
        id: "f-1", name: "Chicken", unit: "100g", kcal: 165, protein: 31, carbs: 0, fat: 3.6,
        isStarter: true, tags: [.meat], category: .protein)
    try await stores.foods.insertFood(food)

    let mealItem = Fixture.mealItem(
        id: "mi-1", mealId: "m-1", foodId: "f-1", amount: 2.0, kcal: 330, protein: 62, carbs: 0, fat: 7.2)
    let meal = Fixture.meal(id: "m-1", date: 20260821, name: "Lunch", items: [mealItem])
    try await stores.meals.insertMeal(meal)
    try await stores.meals.insertMealItem(mealItem)

    let ex = Fixture.exercise(
        id: "e-1", name: "Bench Press", primaryMuscle: "Chest", unit: "kg",
        equipment: [.barbellRack], movementPattern: .horizontalPush,
        mechanic: .compound, loadClass: .benchPattern)
    try await stores.exercises.insertExercise(ex)

    let night = at(2026, 8, 21, 7)
    try await stores.sleep.insertSleepEntry(
        Fixture.sleep(id: "sl-1", startedAt: night.addingTimeInterval(-8 * 3600), endedAt: night, quality: 4))
    try await stores.bodyWeight.insertBodyWeightEntry(Fixture.bodyWeight(id: "bw-1", recordedAt: night, kg: 82.5))

    let profile = Fixture.profile(
        ageYears: 30, heightCm: 180, weightKg: 85, goal: "muscle_gain", activityLevel: "active",
        trainingDaysPerWeek: 4, trainingExperience: "intermediate", equipment: ["dumbbells"],
        bmr: 1850, tdee: 2590, calorieTarget: 2850, proteinTargetG: 170, fatTargetG: 76, carbsTargetG: 355)
    try await stores.profile.saveProfile(profile)

    let backup = stores.backupService()
    let before = try await backup.rowCounts()
    let json = try await backup.exportToJSON()

    // Import into fresh stores
    let fresh = try StoreBackend.swiftData.makeStores()
    let importBackup = fresh.backupService()

    try await importBackup.importFromJSON(json)
    let after = try await importBackup.rowCounts()

    #expect(before == after)
    #expect(after.foods == 1)
    #expect(after.meals == 1)
    #expect(after.mealItems == 1)
    #expect(after.sleepEntries == 1)
    #expect(after.bodyWeightEntries == 1)
    #expect(after.hasProfile)

    let importedFood = try await fresh.foods.food(byId: "f-1")
    #expect(importedFood?.name == "Chicken")
    #expect(importedFood?.tags.contains(.meat) == true)
}

// MARK: - F5: fasting and body measurements (1.10.0)

@Suite("Backup — fasting and body measurements")
struct BackupFastingMeasurementTests {
    @Test("fasts and measurements round-trip; the file holds no photo id")
    func roundTripWithoutPhotos() async throws {
        let src = try newStore().0
        let fast = FastingSession(id: "f1", startedAt: t0, targetMinutes: 1080, preset: .eighteenSix,
                                  endedAt: t0.addingTimeInterval(18 * 3600), updatedAt: t0)
        let running = FastingSession(id: "f2", startedAt: t0.addingTimeInterval(86_400), targetMinutes: 840,
                                     preset: .custom, updatedAt: t0)
        let m = BodyMeasurementEntry(id: "m1", recordedAt: t0, waistCm: 80.5, chestCm: 99, hipsCm: 97,
                                     armCm: 34, thighCm: 57.5, note: "after run",
                                     photoIds: ["7C0D3B8E-0000-4000-8000-000000000001"], updatedAt: t0)
        try await src.saveFastingSession(fast)
        try await src.saveFastingSession(running)
        try await src.saveBodyMeasurement(m)

        let data = try await makeService(src).exportToJSON()
        let text = try #require(String(data: data, encoding: .utf8))
        #expect(!text.contains("7C0D3B8E"), "photo ids never leave the device")
        #expect(!text.contains("photoIds"))
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(root["version"] as? String == BackupService.currentVersion)

        let dst = try newStore().0
        try await makeService(dst).importFromJSON(data)
        #expect(try await dst.allFastingSessions() == [fast, running])
        var expected = m
        expected.photoIds = []
        #expect(try await dst.bodyMeasurement(byId: "m1") == expected)
        let counts = try await makeService(dst).rowCounts()
        #expect(counts.fastingSessions == 2 && counts.bodyMeasurements == 1)
    }

    @Test("restoring on the same device keeps the photos an entry already has")
    func restoreKeepsLocalPhotos() async throws {
        let store = try newStore().0
        let photo = "7C0D3B8E-0000-4000-8000-000000000002"
        try await store.saveBodyMeasurement(BodyMeasurementEntry(
            id: "m1", recordedAt: t0, waistCm: 80, photoIds: [photo], updatedAt: t0))
        let data = try await makeService(store).exportToJSON()
        try await store.saveBodyMeasurement(BodyMeasurementEntry(
            id: "m1", recordedAt: t0, waistCm: 79, photoIds: [photo], updatedAt: t0))
        try await makeService(store).importFromJSON(data)
        let restored = try #require(try await store.bodyMeasurement(byId: "m1"))
        #expect(restored.waistCm == 80)
        #expect(restored.photoIds == [photo])
    }

    @Test("a backup from before F5 imports and leaves fasts and measurements alone")
    func preF5Backup() async throws {
        let dst = try newStore().0
        try await dst.saveFastingSession(FastingSession(id: "f", startedAt: t0, targetMinutes: 960,
                                                        preset: .sixteenEight, updatedAt: t0))
        try await makeService(dst).importFromJSON(try json(["version": "1.9.0", "data": [String: Any]()]))
        #expect(try await dst.allFastingSessions().count == 1)
    }

    @Test("malformed fasts and empty measurements are skipped, not fatal")
    func malformedRows() async throws {
        let dst = try newStore().0
        let payload: [String: Any] = ["version": "1.10.0", "data": [
            "fastingSessions": [["id": "x"], ["id": "y", "startedAt": "2026-03-01T20:00:00Z", "targetMinutes": 0]],
            "bodyMeasurements": [["id": "m", "recordedAt": "2026-03-01T08:00:00Z", "waistCm": 5]],
        ]]
        try await makeService(dst).importFromJSON(try json(payload))
        #expect(try await dst.allFastingSessions().isEmpty)
        #expect(try await dst.allBodyMeasurements().isEmpty)
    }
}
