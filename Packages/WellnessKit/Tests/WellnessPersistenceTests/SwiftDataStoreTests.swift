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
    }

    // MARK: - DATA-8: real SQLite sidecar names

    @Test("sidecar URLs use a dash suffix on the full file name")
    func sidecarNames() {
        let base = URL(filePath: "/tmp/dir/Viewing.store")
        #expect(WellnessContainer.sidecar(of: base, "-shm").lastPathComponent == "Viewing.store-shm")
        #expect(WellnessContainer.sidecar(of: base, "-wal").lastPathComponent == "Viewing.store-wal")
    }

    // MARK: - DATA-9: versioned schema

    @Test("the versioned schema covers every model in the container schema")
    func versionedSchemaMatchesContainerSchema() {
        let v1 = Schema(WellnessSchemaV1.models)
        #expect(Set(v1.entities.map(\.name)) == Set(WellnessContainer.schema.entities.map(\.name)))
        #expect(WellnessMigrationPlan.schemas.count == 1)
        #expect(WellnessMigrationPlan.stages.isEmpty)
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
}
