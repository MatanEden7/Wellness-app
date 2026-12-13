import Testing
import Foundation
import SwiftData
import WellnessModels
import WellnessTestSupport
@testable import WellnessPersistence

// SwiftData-only behaviour: what is NOT part of the store-protocol contract (that lives in
// Contract/). Tombstone, sync-clock and reset behaviour is in SyncEnvelopeTests.

private func newStore() throws -> SwiftDataStore {
    SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
}

// MARK: - Batched joins (PERF-1)

@Suite("SwiftDataStore")
struct SwiftDataStoreTests {

    @Test("mealsInRange joins items for many meals in one pass")
    func mealsInRangeJoinsItems() async throws {
        let store = try newStore()
        for n in 0..<25 {
            let id = "m\(n)"
            let items = (0..<3).map {
                Fixture.mealItem(id: "\(id)-\($0)", mealId: id, kcal: 10, protein: 0, carbs: 0, fat: 0)
            }
            try await store.insertMeal(Fixture.meal(id: id, date: dateInt(2026, 1, 5), name: id, items: items))
        }
        let meals = try await store.mealsInRange(start: at(2026, 1, 5, 0), end: at(2026, 1, 6, 0))
        #expect(meals.count == 25)
        #expect(meals.allSatisfy { $0.items.count == 3 })
        #expect(meals.allSatisfy { m in m.items.allSatisfy { $0.mealId == m.id } })   // grouped to the right parent
    }

    // MARK: - Purge

    @Test("purgeTombstones removes old tombstones of every kind")
    func purgeAcrossTables() async throws {
        let s = try newStore()
        try await s.insertMeal(Fixture.meal(id: "m", items: [Fixture.mealItem(id: "i", mealId: "m")]))
        try await s.deleteMeal(id: "m")
        try await s.purgeTombstones(olderThan: .distantFuture)
        let ctx = ModelContext(s.modelContainer)
        #expect(try ctx.fetch(FetchDescriptor<SDMeal>()).isEmpty)
        #expect(try ctx.fetch(FetchDescriptor<SDMealItem>()).isEmpty)   // the cascaded child tombstone goes too
    }

    @Test("purgeTombstones with a horizon in the past keeps fresh tombstones")
    func purgeKeepsRecentTombstones() async throws {
        let s = try newStore()
        try await s.insertMeal(Fixture.meal(id: "m"))
        try await s.deleteMeal(id: "m")
        try await s.purgeTombstones(olderThan: .distantPast)
        let ctx = ModelContext(s.modelContainer)
        #expect(try ctx.fetch(FetchDescriptor<SDMeal>()).count == 1)
    }

    // MARK: - Hard-delete primitives

    @Test("deleteAllScheduledEvents also clears every per-occurrence record")
    func deleteAllEventsClearsOccurrences() async throws {
        let s = try newStore()
        try await s.insertScheduledEvent(Fixture.event(id: "ev"))
        try await s.upsertEventOccurrence(Fixture.occurrence(eventId: "ev"))

        try await s.deleteAllScheduledEvents()

        // Hard delete: a tombstone would suppress the row a restore writes straight back.
        let ctx = ModelContext(s.modelContainer)
        #expect(try ctx.fetch(FetchDescriptor<SDScheduledEvent>()).isEmpty)
        #expect(try ctx.fetch(FetchDescriptor<SDEventOccurrence>()).isEmpty)
    }

    @Test("deleteAllData empties every table, children included")
    func deleteAllDataEmptiesEverything() async throws {
        let s = try newStore()
        try await s.insertFood(Fixture.food())
        try await s.insertMeal(Fixture.meal(items: [Fixture.mealItem()]))
        try await s.insertMealTemplate(Fixture.mealTemplate(items: [Fixture.mealTemplateItem()]))
        try await s.insertExercise(Fixture.exercise())
        try await s.insertWorkoutTemplate(Fixture.workoutTemplate(exercises: [Fixture.templateExercise()]))
        try await s.insertWorkoutSession(Fixture.session(sets: [Fixture.setEntry()]))
        try await s.insertSleepEntry(Fixture.sleep())
        try await s.insertBodyWeightEntry(Fixture.bodyWeight())
        try await s.insertScheduledEvent(Fixture.event())
        try await s.upsertEventOccurrence(Fixture.occurrence())
        try await s.saveProfile(Fixture.profile())
        try await s.saveWaterDay(WaterDay(date: LocalDate(year: 2026, month: 3, day: 1), glasses: 3, updatedAt: at(2026, 3, 1)))
        try await s.saveFastingSession(FastingSession(startedAt: at(2026, 3, 1), targetMinutes: 960, preset: .sixteenEight, updatedAt: at(2026, 3, 1)))
        try await s.saveBodyMeasurement(BodyMeasurementEntry(recordedAt: at(2026, 3, 1), waistCm: 80, updatedAt: at(2026, 3, 1)))

        try await s.deleteAllData()

        let ctx = ModelContext(s.modelContainer)
        #expect(try ctx.fetchCount(FetchDescriptor<SDFoodItem>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<SDMeal>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<SDMealItem>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<SDMealTemplate>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<SDMealTemplateItem>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<SDExercise>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<SDWorkoutTemplate>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<SDTemplateExercise>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<SDWorkoutSession>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<SDSetEntry>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<SDSleepEntry>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<SDBodyWeightEntry>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<SDScheduledEvent>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<SDEventOccurrence>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<SDUserProfile>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<SDWaterDay>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<SDFastingSession>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<SDBodyMeasurement>()) == 0)
    }

    // MARK: - DATA-9: versioned schema

    @Test("the versioned schema covers every model in the container schema")
    func versionedSchemaMatchesContainerSchema() {
        let v1 = Schema(WellnessSchemaV1.models)
        let v2 = Schema(WellnessSchemaV2.models)
        let v3 = Schema(WellnessSchemaV3.models)
        let v4 = Schema(WellnessSchemaV4.models)
        let v5 = Schema(WellnessSchemaV5.models)
        let current = Set(WellnessContainer.schema.entities.map(\.name))
        // 5.0.0 added two tables (fasting, measurements); 4.0.0 added one (water).
        let beforeF5 = current.subtracting(["SDFastingSession", "SDBodyMeasurement"])
        let beforeWater = beforeF5.subtracting(["SDWaterDay"])
        #expect(Set(v1.entities.map(\.name)) == beforeWater)
        #expect(Set(v2.entities.map(\.name)) == beforeWater)
        #expect(Set(v3.entities.map(\.name)) == beforeWater)
        #expect(Set(v4.entities.map(\.name)) == beforeF5)
        #expect(Set(v5.entities.map(\.name)) == current)
        #expect(WellnessMigrationPlan.schemas.count == 5)
        #expect(WellnessMigrationPlan.stages.count == 4)
    }

    @Test("an on-disk store created under the migration plan reopens with its data")
    func onDiskStoreReopens() async throws {
        let dir = URL.temporaryDirectory.appending(path: "schema-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "Upgrade.store")

        func open() throws -> ModelContainer {
            try ModelContainer(
                for: WellnessContainer.schema, migrationPlan: WellnessMigrationPlan.self,
                configurations: [ModelConfiguration(schema: WellnessContainer.schema, url: url)])
        }
        do {
            let store = SwiftDataStore(modelContainer: try open())
            try await store.insertMeal(Fixture.meal(id: "m", name: "Kept"))
        }
        let reopened = SwiftDataStore(modelContainer: try open())
        #expect(try await reopened.allMeals().map(\.name) == ["Kept"])
    }

    @Test("a 1.0.0 store (as on devices today) opens as 2.0.0 with every row intact")
    func v1StoreMigratesToV2() async throws {
        let dir = URL.temporaryDirectory.appending(path: "schema-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "Old.store")

        // Write with the frozen 1.0.0 models, no migration plan: exactly what an
        // installed build left on disk.
        do {
            let v1 = Schema(versionedSchema: WellnessSchemaV1.self)
            let old = try ModelContainer(for: v1, configurations: [ModelConfiguration(schema: v1, url: url)])
            let context = ModelContext(old)
            context.insert(WellnessSchemaV1.SDMeal(Fixture.meal(id: "m", name: "Old meal")))
            context.insert(WellnessSchemaV1.SDFoodItem(Fixture.food(id: "f", name: "Old food")))
            try context.save()
        }

        let current = try ModelContainer(
            for: WellnessContainer.schema, migrationPlan: WellnessMigrationPlan.self,
            configurations: [ModelConfiguration(schema: WellnessContainer.schema, url: url)])
        let store = SwiftDataStore(modelContainer: current)
        #expect(try await store.allMeals().map(\.name) == ["Old meal"])
        #expect(try await store.food(byId: "f")?.name == "Old food")
        // Still writable after the upgrade.
        try await store.insertMeal(Fixture.meal(id: "m2", name: "New meal"))
        #expect(try await store.allMeals().count == 2)
    }

    @Test("a 2.0.0 store opens as 3.0.0: rows intact, barcode and quick-add name empty until set")
    func v2StoreMigratesToV3() async throws {
        let dir = URL.temporaryDirectory.appending(path: "schema-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "V2.store")

        do {
            let v2 = Schema(versionedSchema: WellnessSchemaV2.self)
            let old = try ModelContainer(for: v2, configurations: [ModelConfiguration(schema: v2, url: url)])
            let context = ModelContext(old)
            context.insert(WellnessSchemaV2.SDMeal(Fixture.meal(id: "m", name: "V2 meal")))
            context.insert(WellnessSchemaV2.SDMealItem(MealItem(
                id: "i", mealId: "m", foodId: "f", amount: 100, kcal: 120, protein: 3, carbs: 20, fat: 2)))
            context.insert(WellnessSchemaV2.SDFoodItem(Fixture.food(id: "f", name: "V2 food")))
            try context.save()
        }

        let current = try ModelContainer(
            for: WellnessContainer.schema, migrationPlan: WellnessMigrationPlan.self,
            configurations: [ModelConfiguration(schema: WellnessContainer.schema, url: url)])
        let store = SwiftDataStore(modelContainer: current)
        let food = try #require(try await store.food(byId: "f"))
        #expect(food.name == "V2 food")
        #expect(food.barcode == nil)
        let items = try await store.allMeals().flatMap(\.items)
        #expect(items.map(\.kcal) == [120])
        #expect(items.first?.quickName == nil)

        var scanned = food
        scanned.barcode = "7290000000001"
        try await store.updateFood(scanned)
        #expect(try await store.food(byId: "f")?.barcode == "7290000000001")
    }

    @Test("a 3.0.0 store opens as 4.0.0: rows intact, water empty and writable")
    func v3StoreMigratesToV4() async throws {
        let dir = URL.temporaryDirectory.appending(path: "schema-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "V3.store")

        do {
            let v3 = Schema(versionedSchema: WellnessSchemaV3.self)
            let old = try ModelContainer(for: v3, configurations: [ModelConfiguration(schema: v3, url: url)])
            let context = ModelContext(old)
            var food = Fixture.food(id: "f", name: "V3 food")
            food.barcode = "7290000000001"
            context.insert(WellnessSchemaV3.SDFoodItem(food))
            context.insert(WellnessSchemaV3.SDMeal(Fixture.meal(id: "m", name: "V3 meal")))
            try context.save()
        }

        let current = try ModelContainer(
            for: WellnessContainer.schema, migrationPlan: WellnessMigrationPlan.self,
            configurations: [ModelConfiguration(schema: WellnessContainer.schema, url: url)])
        let store = SwiftDataStore(modelContainer: current)
        #expect(try await store.food(byId: "f")?.barcode == "7290000000001")
        #expect(try await store.allMeals().map(\.name) == ["V3 meal"])
        #expect(try await store.allWaterDays().isEmpty)

        let day = LocalDate(year: 2026, month: 3, day: 1)
        try await store.saveWaterDay(WaterDay(date: day, glasses: 2, updatedAt: at(2026, 3, 1, 9)))
        #expect(try await store.waterDay(on: day)?.glasses == 2)
    }

    @Test("a 4.0.0 store opens as 5.0.0: rows intact, fasting and measurements empty and writable")
    func v4StoreMigratesToV5() async throws {
        let dir = URL.temporaryDirectory.appending(path: "schema-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "V4.store")

        do {
            let v4 = Schema(versionedSchema: WellnessSchemaV4.self)
            let old = try ModelContainer(for: v4, configurations: [ModelConfiguration(schema: v4, url: url)])
            let context = ModelContext(old)
            context.insert(WellnessSchemaV4.SDMeal(Fixture.meal(id: "m", name: "V4 meal")))
            context.insert(WellnessSchemaV4.SDWaterDay(
                WaterDay(date: LocalDate(year: 2026, month: 3, day: 1), glasses: 4, updatedAt: at(2026, 3, 1, 9))))
            try context.save()
        }

        let current = try ModelContainer(
            for: WellnessContainer.schema, migrationPlan: WellnessMigrationPlan.self,
            configurations: [ModelConfiguration(schema: WellnessContainer.schema, url: url)])
        let store = SwiftDataStore(modelContainer: current)
        #expect(try await store.allMeals().map(\.name) == ["V4 meal"])
        #expect(try await store.allWaterDays().map(\.glasses) == [4])
        #expect(try await store.allFastingSessions().isEmpty)
        #expect(try await store.allBodyMeasurements().isEmpty)

        let fast = FastingSession(startedAt: at(2026, 3, 1, 20), targetMinutes: 960, preset: .sixteenEight,
                                  updatedAt: at(2026, 3, 1, 20))
        try await store.saveFastingSession(fast)
        try await store.saveBodyMeasurement(BodyMeasurementEntry(
            id: "b", recordedAt: at(2026, 3, 2), waistCm: 81.5, updatedAt: at(2026, 3, 2)))
        #expect(try await store.fastingSession(byId: fast.id) == fast)
        #expect(try await store.bodyMeasurement(byId: "b")?.waistCm == 81.5)
    }
}

// MARK: - Round trip per table (BR-3)

/// Every `SD*` table taken through insert → update → delete → re-insert on real SwiftData.
///
/// Each step runs `SwiftDataStore`'s generic id lookup (`findIncludingTombstoned`) for that
/// model. That lookup crashed every write in an optimised build when its predicate went
/// through the `UIDKeyed` protocol requirement instead of the model's own key path (BR-3);
/// Debug never saw it. `tools/test.sh release` runs this suite with `-c release`.
@Suite("SwiftDataStore round trip per table")
struct SwiftDataStoreRoundTripTests {

    enum Table: String, CaseIterable, Sendable, CustomTestStringConvertible {
        case food, meal, mealItem, mealTemplate, mealTemplateItem
        case exercise, workoutTemplate, templateExercise, workoutSession, setEntry
        case sleep, bodyWeight, scheduledEvent, eventOccurrence, waterDay, profile
        case fastingSession, bodyMeasurement
        var testDescription: String { rawValue }
    }

    /// Exactly one stored row has `uid`, and it is live: the re-insert revived the
    /// tombstone instead of adding a second row. Filtered in memory on purpose — this
    /// must not go through the predicate under test.
    private func expectOneLiveRow<T: PersistentModel & SyncTracked & UIDKeyed>(
        _ s: SwiftDataStore, _ type: T.Type, _ uid: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        let rows = try ModelContext(s.modelContainer).fetch(FetchDescriptor<T>()).filter { $0.uid == uid }
        #expect(rows.count == 1, sourceLocation: sourceLocation)
        #expect(rows.allSatisfy { !$0.isTombstoned }, sourceLocation: sourceLocation)
    }

    @Test("BR-3: insert, update, delete and re-insert a row", arguments: Table.allCases)
    func roundTrip(_ table: Table) async throws {
        let s = try newStore()
        switch table {
        case .food:
            try await s.insertFood(Fixture.food(id: "x", name: "A"))
            try await s.updateFood(Fixture.food(id: "x", name: "B"))
            #expect(try await s.food(byId: "x")?.name == "B")
            try await s.deleteFood(id: "x")
            #expect(try await s.food(byId: "x") == nil)
            try await s.insertFood(Fixture.food(id: "x", name: "C"))
            #expect(try await s.food(byId: "x")?.name == "C")
            try expectOneLiveRow(s, SDFoodItem.self, "x")

        case .meal:
            try await s.insertMeal(Fixture.meal(id: "x", name: "A"))
            try await s.updateMeal(Fixture.meal(id: "x", name: "B"))
            #expect(try await s.meal(byId: "x")?.name == "B")
            try await s.deleteMeal(id: "x")
            #expect(try await s.meal(byId: "x") == nil)
            try await s.insertMeal(Fixture.meal(id: "x", name: "C"))
            #expect(try await s.meal(byId: "x")?.name == "C")
            try expectOneLiveRow(s, SDMeal.self, "x")

        case .mealItem:
            try await s.insertMeal(Fixture.meal(id: "m"))
            try await s.insertMealItem(Fixture.mealItem(id: "x", mealId: "m", amount: 1))
            try await s.updateMealItem(Fixture.mealItem(id: "x", mealId: "m", amount: 2))
            #expect(try await s.mealItems(byMealId: "m").map(\.amount) == [2])
            try await s.deleteMealItem(id: "x")
            #expect(try await s.mealItems(byMealId: "m").isEmpty)
            try await s.insertMealItem(Fixture.mealItem(id: "x", mealId: "m", amount: 3))
            #expect(try await s.mealItems(byMealId: "m").map(\.amount) == [3])
            try expectOneLiveRow(s, SDMealItem.self, "x")

        case .mealTemplate:
            try await s.insertMealTemplate(Fixture.mealTemplate(id: "x", name: "A"))
            try await s.updateMealTemplate(Fixture.mealTemplate(id: "x", name: "B"))
            try await s.setMealTemplateFavorite(id: "x", isFavorite: true)
            let updated = try await s.mealTemplate(byId: "x")
            #expect(updated?.name == "B")
            #expect(updated?.isFavorite == true)
            try await s.deleteMealTemplate(id: "x")
            #expect(try await s.mealTemplate(byId: "x") == nil)
            try await s.insertMealTemplate(Fixture.mealTemplate(id: "x", name: "C"))
            #expect(try await s.mealTemplate(byId: "x")?.name == "C")
            try expectOneLiveRow(s, SDMealTemplate.self, "x")

        case .mealTemplateItem:
            try await s.insertMealTemplate(Fixture.mealTemplate(id: "t"))
            try await s.insertMealTemplateItem(Fixture.mealTemplateItem(id: "x", templateId: "t", amount: 1))
            try await s.updateMealTemplateItem(Fixture.mealTemplateItem(id: "x", templateId: "t", amount: 2))
            #expect(try await s.mealTemplateItems(byTemplateId: "t").map(\.amount) == [2])
            try await s.deleteMealTemplateItem(id: "x")
            #expect(try await s.mealTemplateItems(byTemplateId: "t").isEmpty)
            try await s.insertMealTemplateItem(Fixture.mealTemplateItem(id: "x", templateId: "t", amount: 3))
            #expect(try await s.mealTemplateItems(byTemplateId: "t").map(\.amount) == [3])
            try expectOneLiveRow(s, SDMealTemplateItem.self, "x")

        case .exercise:
            try await s.insertExercise(Fixture.exercise(id: "x", name: "A"))
            try await s.updateExercise(Fixture.exercise(id: "x", name: "B"))
            #expect(try await s.exercise(byId: "x")?.name == "B")
            try await s.deleteExercise(id: "x")
            #expect(try await s.exercise(byId: "x") == nil)
            try await s.insertExercise(Fixture.exercise(id: "x", name: "C"))
            #expect(try await s.exercise(byId: "x")?.name == "C")
            try expectOneLiveRow(s, SDExercise.self, "x")

        case .workoutTemplate:
            try await s.insertWorkoutTemplate(Fixture.workoutTemplate(id: "x", name: "A"))
            try await s.updateWorkoutTemplate(Fixture.workoutTemplate(id: "x", name: "B"))
            try await s.setWorkoutTemplateFavorite(id: "x", isFavorite: true)
            let updated = try await s.workoutTemplate(byId: "x")
            #expect(updated?.name == "B")
            #expect(updated?.isFavorite == true)
            try await s.deleteWorkoutTemplate(id: "x")
            #expect(try await s.workoutTemplate(byId: "x") == nil)
            try await s.insertWorkoutTemplate(Fixture.workoutTemplate(id: "x", name: "C"))
            #expect(try await s.workoutTemplate(byId: "x")?.name == "C")
            try expectOneLiveRow(s, SDWorkoutTemplate.self, "x")

        case .templateExercise:
            try await s.insertWorkoutTemplate(Fixture.workoutTemplate(id: "t"))
            try await s.insertTemplateExercise(Fixture.templateExercise(id: "x", templateId: "t", sets: 1))
            try await s.updateTemplateExercise(Fixture.templateExercise(id: "x", templateId: "t", sets: 2))
            #expect(try await s.templateExercises(byTemplateId: "t").map(\.defaultSets) == [2])
            try await s.deleteTemplateExercise(id: "x")
            #expect(try await s.templateExercises(byTemplateId: "t").isEmpty)
            try await s.insertTemplateExercise(Fixture.templateExercise(id: "x", templateId: "t", sets: 3))
            #expect(try await s.templateExercises(byTemplateId: "t").map(\.defaultSets) == [3])
            try expectOneLiveRow(s, SDTemplateExercise.self, "x")

        case .workoutSession:
            try await s.insertWorkoutSession(Fixture.session(id: "x", note: "A"))
            try await s.updateWorkoutSession(Fixture.session(id: "x", note: "B"))
            #expect(try await s.workoutSession(byId: "x")?.note == "B")
            try await s.deleteWorkoutSession(id: "x")
            #expect(try await s.workoutSession(byId: "x") == nil)
            try await s.insertWorkoutSession(Fixture.session(id: "x", note: "C"))
            #expect(try await s.workoutSession(byId: "x")?.note == "C")
            try expectOneLiveRow(s, SDWorkoutSession.self, "x")

        case .setEntry:
            try await s.insertWorkoutSession(Fixture.session(id: "w"))
            try await s.insertSetEntry(Fixture.setEntry(id: "x", sessionId: "w", reps: 1))
            try await s.updateSetEntry(Fixture.setEntry(id: "x", sessionId: "w", reps: 2))
            #expect(try await s.setEntries(bySessionId: "w").map(\.reps) == [2])
            try await s.deleteSetEntry(id: "x")
            #expect(try await s.setEntries(bySessionId: "w").isEmpty)
            try await s.insertSetEntry(Fixture.setEntry(id: "x", sessionId: "w", reps: 3))
            #expect(try await s.setEntries(bySessionId: "w").map(\.reps) == [3])
            try expectOneLiveRow(s, SDSetEntry.self, "x")

        case .sleep:
            try await s.insertSleepEntry(Fixture.sleep(id: "x", quality: 1))
            try await s.updateSleepEntry(Fixture.sleep(id: "x", quality: 2))
            #expect(try await s.sleepEntry(byId: "x")?.quality == 2)
            try await s.deleteSleepEntry(id: "x")
            #expect(try await s.sleepEntry(byId: "x") == nil)
            try await s.insertSleepEntry(Fixture.sleep(id: "x", quality: 3))
            #expect(try await s.sleepEntry(byId: "x")?.quality == 3)
            try expectOneLiveRow(s, SDSleepEntry.self, "x")

        case .bodyWeight:
            try await s.insertBodyWeightEntry(Fixture.bodyWeight(id: "x", kg: 81))
            try await s.updateBodyWeightEntry(Fixture.bodyWeight(id: "x", kg: 82))
            #expect(try await s.bodyWeightEntry(byId: "x")?.kg == 82)
            try await s.deleteBodyWeightEntry(id: "x")
            #expect(try await s.bodyWeightEntry(byId: "x") == nil)
            try await s.insertBodyWeightEntry(Fixture.bodyWeight(id: "x", kg: 83))
            #expect(try await s.bodyWeightEntry(byId: "x")?.kg == 83)
            try expectOneLiveRow(s, SDBodyWeightEntry.self, "x")

        case .scheduledEvent:
            try await s.insertScheduledEvent(Fixture.event(id: "x", title: "A"))
            try await s.updateScheduledEvent(Fixture.event(id: "x", title: "B"))
            #expect(try await s.scheduledEvent(byId: "x")?.title == "B")
            try await s.deleteScheduledEvent(id: "x")
            #expect(try await s.scheduledEvent(byId: "x") == nil)
            try await s.insertScheduledEvent(Fixture.event(id: "x", title: "C"))
            #expect(try await s.scheduledEvent(byId: "x")?.title == "C")
            try expectOneLiveRow(s, SDScheduledEvent.self, "x")

        case .eventOccurrence:
            let day = LocalDate(year: 2026, month: 3, day: 10)
            try await s.upsertEventOccurrence(Fixture.occurrence(eventId: "ev", date: day, status: .completed))
            try await s.upsertEventOccurrence(Fixture.occurrence(eventId: "ev", date: day, status: .skipped))
            #expect(try await s.allEventOccurrences().map(\.status) == [.skipped])
            try await s.deleteEventOccurrence(eventId: "ev", date: day)
            #expect(try await s.allEventOccurrences().isEmpty)
            try await s.upsertEventOccurrence(Fixture.occurrence(eventId: "ev", date: day, status: .completed))
            #expect(try await s.allEventOccurrences().map(\.status) == [.completed])
            try expectOneLiveRow(s, SDEventOccurrence.self, EventOccurrence.key(eventId: "ev", date: day))

        case .waterDay:
            let day = LocalDate(year: 2026, month: 3, day: 10)
            try await s.saveWaterDay(WaterDay(date: day, glasses: 1, updatedAt: at(2026, 3, 10, 8)))
            try await s.saveWaterDay(WaterDay(date: day, glasses: 2, updatedAt: at(2026, 3, 10, 9)))
            #expect(try await s.waterDay(on: day)?.glasses == 2)
            try await s.deleteWaterDay(on: day)
            #expect(try await s.waterDay(on: day) == nil)
            try await s.saveWaterDay(WaterDay(date: day, glasses: 3, updatedAt: at(2026, 3, 10, 10)))
            #expect(try await s.waterDay(on: day)?.glasses == 3)
            try expectOneLiveRow(s, SDWaterDay.self, WaterDay.key(day))

        case .fastingSession:
            let t = at(2026, 3, 10, 8)
            var f = FastingSession(id: "fast-1", startedAt: t, targetMinutes: 960, preset: .sixteenEight, updatedAt: t)
            try await s.saveFastingSession(f)
            f.endedAt = at(2026, 3, 11, 0); f.updatedAt = at(2026, 3, 11, 0)
            try await s.saveFastingSession(f)
            #expect(try await s.fastingSession(byId: "fast-1")?.endedAt == at(2026, 3, 11, 0))
            try await s.deleteFastingSession(id: "fast-1")
            #expect(try await s.fastingSession(byId: "fast-1") == nil)
            f.targetMinutes = 1080; f.updatedAt = at(2026, 3, 12, 8)
            try await s.saveFastingSession(f)
            #expect(try await s.fastingSession(byId: "fast-1")?.targetMinutes == 1080)
            try expectOneLiveRow(s, SDFastingSession.self, "fast-1")
        case .bodyMeasurement:
            let t = at(2026, 3, 10, 8)
            var m = BodyMeasurementEntry(id: "meas-1", recordedAt: t, waistCm: 80, updatedAt: t)
            try await s.saveBodyMeasurement(m)
            m.waistCm = 79; m.updatedAt = at(2026, 3, 10, 9)
            try await s.saveBodyMeasurement(m)
            #expect(try await s.bodyMeasurement(byId: "meas-1")?.waistCm == 79)
            try await s.deleteBodyMeasurement(id: "meas-1")
            #expect(try await s.bodyMeasurement(byId: "meas-1") == nil)
            m.waistCm = 78; m.updatedAt = at(2026, 3, 10, 10)
            try await s.saveBodyMeasurement(m)
            #expect(try await s.bodyMeasurement(byId: "meas-1")?.waistCm == 78)
            try expectOneLiveRow(s, SDBodyMeasurement.self, "meas-1")
        case .profile:
            // Not UIDKeyed (one row under a fixed key, concrete predicate); here so every
            // table in the schema runs in the Release layer.
            try await s.saveProfile(Fixture.profile(weightKg: 80))
            try await s.saveProfile(Fixture.profile(weightKg: 81))
            #expect(try await s.profile()?.weightKg == 81)
            try await s.deleteProfile()
            #expect(try await s.profile() == nil)
            try await s.saveProfile(Fixture.profile(weightKg: 82))
            #expect(try await s.profile()?.weightKg == 82)
            #expect(try ModelContext(s.modelContainer).fetch(FetchDescriptor<SDUserProfile>()).count == 1)
        }
    }

    @Test("every persisted model has a round-trip case")
    func everyModelCovered() {
        // A new table added to the schema without a case above fails here.
        #expect(WellnessContainer.modelTypes.count == Table.allCases.count)
    }
}
