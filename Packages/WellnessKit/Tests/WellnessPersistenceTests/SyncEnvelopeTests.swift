import Testing
import Foundation
import SwiftData
import WellnessModels
import WellnessTestSupport
@testable import WellnessPersistence

// T1a — the local half of the sync engine. See docs/TRAINER_PLATFORM_PLAN.md §2.5.
//
// These tests exist because a missed tombstone filter makes deleted meals
// reappear, and a missed sync clock makes last-write-wins compare nulls. Both
// fail silently in normal use and only surface once two devices disagree.

private func newStore() throws -> SwiftDataStore {
    let container = try WellnessContainer.create(inMemory: true)
    return SwiftDataStore(modelContainer: container)
}

private func makeFood(_ id: String, _ name: String = "Food") -> FoodItem {
    FoodItem(id: id, name: name, unit: "100g",
             kcalPerUnit: 100, proteinPerUnit: 10, carbsPerUnit: 20, fatPerUnit: 5)
}

// MARK: - Deletes are soft, and invisible to readers

@Test("delete hides the row from every read path")
func deleteHidesFromReads() async throws {
    let store = try newStore()
    try await store.insertFood(makeFood("f-1", "Chicken"))
    try await store.insertFood(makeFood("f-2", "Rice"))

    try await store.deleteFood(id: "f-1")

    #expect(try await store.allFoods().count == 1)
    #expect(try await store.food(byId: "f-1") == nil)
    #expect(try await store.userFoods().contains { $0.id == "f-1" } == false)
    // The survivor is untouched.
    #expect(try await store.food(byId: "f-2")?.name == "Rice")
}

@Test("delete retains the row as a tombstone rather than destroying it")
func deleteRetainsTombstone() async throws {
    let container = try WellnessContainer.create(inMemory: true)
    let store = SwiftDataStore(modelContainer: container)
    try await store.insertFood(makeFood("f-1"))
    try await store.deleteFood(id: "f-1")

    // Reach past the store's filtering to prove the row still exists — this is
    // what lets the deletion propagate to other devices in T1b.
    let ctx = ModelContext(container)
    let rows = try ctx.fetch(FetchDescriptor<SDFoodItem>())
    #expect(rows.count == 1)
    #expect(rows[0].syncDeletedAt != nil)
    #expect(rows[0].isTombstoned)
}

@Test("deleting a meal tombstones its items too")
func deleteCascadesToChildren() async throws {
    let store = try newStore()
    let meal = Meal(id: "m-1", date: 20260904, name: "Lunch", items: [
        MealItem(id: "mi-1", mealId: "m-1", foodId: "f-1",
                 amount: 1, kcal: 100, protein: 10, carbs: 20, fat: 5)
    ])
    try await store.insertMeal(meal)
    #expect(try await store.mealItems(byMealId: "m-1").count == 1)

    try await store.deleteMeal(id: "m-1")

    #expect(try await store.allMeals().isEmpty)
    #expect(try await store.mealItems(byMealId: "m-1").isEmpty)
}

// MARK: - The sync clock

@Test("every write stamps the sync clock")
func writesStampTheClock() async throws {
    let container = try WellnessContainer.create(inMemory: true)
    let store = SwiftDataStore(modelContainer: container)
    let ctx = ModelContext(container)

    try await store.insertFood(makeFood("f-1"))
    let afterInsert = try ctx.fetch(FetchDescriptor<SDFoodItem>())[0].syncUpdatedAt
    #expect(afterInsert > .distantPast)

    var updated = makeFood("f-1", "Renamed")
    updated.name = "Renamed"
    try await store.updateFood(updated)
    let afterUpdate = try ctx.fetch(FetchDescriptor<SDFoodItem>())[0].syncUpdatedAt
    #expect(afterUpdate >= afterInsert)
}

@Test("a local edit clears the server sequence so it is re-acknowledged")
func localEditClearsServerSeq() async throws {
    let container = try WellnessContainer.create(inMemory: true)
    let store = SwiftDataStore(modelContainer: container)
    let ctx = ModelContext(container)

    try await store.insertFood(makeFood("f-1"))
    // Simulate the server having acknowledged this row.
    let row = try ctx.fetch(FetchDescriptor<SDFoodItem>())[0]
    row.syncServerSeq = 42
    try ctx.save()

    try await store.updateFood(makeFood("f-1", "Edited"))
    #expect(try ctx.fetch(FetchDescriptor<SDFoodItem>())[0].syncServerSeq == nil)
}

@Test("rows default to self-authored provenance")
func defaultOriginIsSelf() async throws {
    let container = try WellnessContainer.create(inMemory: true)
    let store = SwiftDataStore(modelContainer: container)
    try await store.insertFood(makeFood("f-1"))

    let ctx = ModelContext(container)
    #expect(try ctx.fetch(FetchDescriptor<SDFoodItem>())[0].syncOrigin == .selfAuthored)
}

// MARK: - Revive on re-insert (D32, and forced by @Attribute(.unique))

@Test("re-inserting a deleted id revives it instead of duplicating")
func reinsertRevivesTombstone() async throws {
    let container = try WellnessContainer.create(inMemory: true)
    let store = SwiftDataStore(modelContainer: container)

    try await store.insertFood(makeFood("f-1", "Original"))
    try await store.deleteFood(id: "f-1")
    try await store.insertFood(makeFood("f-1", "Restored"))

    // Visible again, with the new values.
    #expect(try await store.food(byId: "f-1")?.name == "Restored")
    // And exactly one row — uid is @Attribute(.unique); a second would be a bug.
    let ctx = ModelContext(container)
    #expect(try ctx.fetch(FetchDescriptor<SDFoodItem>()).count == 1)
    #expect(try ctx.fetch(FetchDescriptor<SDFoodItem>())[0].syncDeletedAt == nil)
}

@Test("a re-seeded catalog id is not suppressed by an old tombstone")
func reseedAfterDeleteWorks() async throws {
    // Catalog ids are stable and identical on every device, so a delete followed
    // by a re-seed hits exactly the same id. This must not vanish.
    let store = try newStore()
    try await store.insertFood(makeFood("chicken_breast", "Chicken Breast"))
    try await store.deleteFood(id: "chicken_breast")
    try await store.insertFood(makeFood("chicken_breast", "Chicken Breast"))

    #expect(try await store.allFoods().count == 1)
    #expect(try await store.food(byId: "chicken_breast") != nil)
}

// MARK: - Purge

@Test("purge drops old tombstones and keeps everything else")
func purgeDropsOldTombstonesOnly() async throws {
    let container = try WellnessContainer.create(inMemory: true)
    let store = SwiftDataStore(modelContainer: container)
    let ctx = ModelContext(container)

    try await store.insertFood(makeFood("live"))
    try await store.insertFood(makeFood("old-tombstone"))
    try await store.insertFood(makeFood("recent-tombstone"))
    try await store.deleteFood(id: "old-tombstone")
    try await store.deleteFood(id: "recent-tombstone")

    // Age one tombstone past a fixed horizon. The store stamps `recent-tombstone` from the
    // wall clock, which is later than any fixed date in the past, so it survives.
    let horizon = at(2020, 1, 1)
    for row in try ctx.fetch(FetchDescriptor<SDFoodItem>()) where row.uid == "old-tombstone" {
        row.syncDeletedAt = horizon.addingTimeInterval(-1)
    }
    try ctx.save()

    try await store.purgeTombstones(olderThan: horizon)

    let remaining = try ctx.fetch(FetchDescriptor<SDFoodItem>()).map(\.uid).sorted()
    #expect(remaining == ["live", "recent-tombstone"])
    // The live row is still readable; purge must not touch it.
    #expect(try await store.food(byId: "live") != nil)
}

@Test("purge never removes a live row however old")
func purgeSparesLiveRows() async throws {
    let container = try WellnessContainer.create(inMemory: true)
    let store = SwiftDataStore(modelContainer: container)
    try await store.insertFood(makeFood("ancient"))

    try await store.purgeTombstones(olderThan: .distantFuture)

    #expect(try await store.food(byId: "ancient") != nil)
}

// MARK: - Reset primitives stay hard deletes

@Test("deleteAllData hard-deletes so a re-seed is not suppressed")
func deleteAllDataIsHard() async throws {
    let container = try WellnessContainer.create(inMemory: true)
    let store = SwiftDataStore(modelContainer: container)
    try await store.insertFood(makeFood("f-1"))

    try await store.deleteAllData()

    let ctx = ModelContext(container)
    #expect(try ctx.fetch(FetchDescriptor<SDFoodItem>()).isEmpty)

    // And a fresh seed of the same id works cleanly afterwards.
    try await store.insertFood(makeFood("f-1"))
    #expect(try await store.allFoods().count == 1)
}

// MARK: - The profile singleton

@Test("profile survives delete-then-save without duplicating its unique key")
func profileSingletonHoldsAfterDelete() async throws {
    let container = try WellnessContainer.create(inMemory: true)
    let store = SwiftDataStore(modelContainer: container)

    let profile = UserProfile(
        sex: "male", ageYears: 30, heightCm: 180, weightKg: 80,
        goal: "maintenance", activityLevel: "moderate", trainingDaysPerWeek: 3
    )
    try await store.saveProfile(profile)
    try await store.deleteProfile()
    try await store.saveProfile(profile)

    #expect(try await store.profile() != nil)
    let ctx = ModelContext(container)
    #expect(try ctx.fetch(FetchDescriptor<SDUserProfile>()).count == 1)
}

// MARK: - Two-container isolation (D38)

@Test("the viewing store is a separate container from the user's own")
func viewingStoreIsSeparate() async throws {
    let own = SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
    let viewing = SwiftDataStore(modelContainer: try WellnessContainer.createViewing(inMemory: true))

    try await own.insertFood(makeFood("mine", "Trainer's food"))
    try await viewing.insertFood(makeFood("theirs", "Client's food"))

    // Neither store can see the other's rows. A single leaked row here is the
    // worst bug this product could have.
    #expect(try await own.food(byId: "theirs") == nil)
    #expect(try await viewing.food(byId: "mine") == nil)
    #expect(try await own.allFoods().count == 1)
    #expect(try await viewing.allFoods().count == 1)
}

@Test("each container keeps its own single profile — the singleton still holds")
func eachContainerHasItsOwnProfile() async throws {
    let own = SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
    let viewing = SwiftDataStore(modelContainer: try WellnessContainer.createViewing(inMemory: true))

    func profile(_ weight: Double) -> UserProfile {
        UserProfile(sex: "male", ageYears: 30, heightCm: 180, weightKg: weight,
                    goal: "maintenance", activityLevel: "moderate", trainingDaysPerWeek: 3)
    }
    try await own.saveProfile(profile(80))
    try await viewing.saveProfile(profile(65))

    // SDUserProfile is keyed on the literal "profile"; two people in ONE
    // container would collide. In two containers both survive intact.
    #expect(try await own.profile()?.weightKg == 80)
    #expect(try await viewing.profile()?.weightKg == 65)
}

@Test("ActiveContext distinguishes self from a client")
func activeContextIdentifies() {
    #expect(ActiveContext.selfUser.isSelf)
    #expect(ActiveContext.selfUser.traineeId == nil)
    #expect(!ActiveContext.trainee(id: "t1").isSelf)
    #expect(ActiveContext.trainee(id: "t1").traineeId == "t1")
}

@Test("destroying the viewing store removes its write-ahead sidecars too")
func destroyRemovesSidecars() throws {
    // Leaving -shm/-wal behind would resurrect part of the previous client's
    // data on next open — which after an unlink is a data leak, not a glitch.
    //
    // Uses its own directory rather than the real store path: tests run in
    // parallel, and a fixed shared path makes this race with anything else
    // touching the viewing store.
    let fm = FileManager.default
    let dir = URL.temporaryDirectory.appending(path: "viewing-\(UUID().uuidString)")
    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: dir) }
    let base = dir.appending(path: "Viewing.store")

    // The REAL SQLite sidecar names: `Viewing.store-shm` / `Viewing.store-wal`.
    // (The old test made `Viewing.store.shm`, which the production code also
    // deleted — so it passed while the real sidecars survived: DATA-8/TST-2.)
    let sidecars = [
        dir.appending(path: "Viewing.store-shm"),
        dir.appending(path: "Viewing.store-wal"),
    ]
    for p in [base] + sidecars {
        fm.createFile(atPath: p.path, contents: Data("x".utf8))
    }

    try WellnessContainer.destroyViewingStore(at: base)

    for p in [base] + sidecars {
        #expect(!fm.fileExists(atPath: p.path), "\(p.lastPathComponent) survived")
    }
}

@Test("destroying an absent viewing store is not an error")
func destroyIsIdempotent() throws {
    let base = URL.temporaryDirectory.appending(path: "absent-\(UUID().uuidString).store")
    try WellnessContainer.destroyViewingStore(at: base)
    try WellnessContainer.destroyViewingStore(at: base)
}
