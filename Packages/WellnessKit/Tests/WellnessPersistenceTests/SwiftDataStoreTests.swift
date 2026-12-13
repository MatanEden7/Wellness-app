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
