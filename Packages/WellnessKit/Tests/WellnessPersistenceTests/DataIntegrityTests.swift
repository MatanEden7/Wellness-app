import Testing
import Foundation
import SwiftData
import WellnessModels
@testable import WellnessPersistence

// Regression tests for the persistence audit (DATA-3/4/5/8/9, PERF-1, TST-1).
// Fixed dates only — nothing here reads the clock.

private func swiftDataStore() throws -> SwiftDataStore {
    SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
}

private let day1 = Date(timeIntervalSince1970: 1_780_000_000)          // fixed instant

// MARK: - DATA-3: an edit must not clobber favorite / origin / createdAt / links

/// The same scenario runs on the in-memory double AND on SwiftData: the double
/// used to accept anything, which is how the bugs passed (TST-1 / ARC-8).
private func editKeepsProtectedFields(
    meals: any MealStore, templates: any MealTemplateStore,
    workouts: any WorkoutTemplateStore, sleep: any SleepStore
) async throws {
    let created = Date(timeIntervalSince1970: 1_700_000_000)
    let logged = Date(timeIntervalSince1970: 1_700_003_600)

    // Meal: a caller rebuilding the model from scratch (as the old editor did).
    try await meals.insertMeal(Meal(id: "m", date: 20260101, name: "Lunch", createdAt: created,
                                    loggedAt: logged, sourceEventId: "ev-1"))
    try await meals.updateMeal(Meal(id: "m", date: 20260101, name: "Late lunch", note: "n",
                                    loggedAt: logged.addingTimeInterval(60)))
    let meal = try #require(try await meals.allMeals().first)
    #expect(meal.name == "Late lunch")
    #expect(meal.note == "n")
    #expect(meal.loggedAt == logged.addingTimeInterval(60))     // the time IS editable
    #expect(meal.createdAt == created)                           // ...createdAt is not
    #expect(meal.sourceEventId == "ev-1")                        // ...nor the event link

    // Meal template.
    try await templates.insertMealTemplate(
        MealTemplate(id: "t", name: "Oats", origin: .generated, isFavorite: true, createdAt: created))
    try await templates.updateMealTemplate(MealTemplate(id: "t", name: "Oats+", origin: .user))
    let template = try #require(try await templates.mealTemplate(byId: "t"))
    #expect(template.name == "Oats+")
    #expect(template.isFavorite)
    #expect(template.origin == .generated)
    #expect(template.createdAt == created)
    try await templates.setMealTemplateFavorite(id: "t", isFavorite: false)
    #expect(try await templates.mealTemplate(byId: "t")?.isFavorite == false)

    // Workout template.
    try await workouts.insertWorkoutTemplate(
        WorkoutTemplate(id: "w", name: "Push", origin: .generated, customRest: true, isFavorite: true))
    try await workouts.updateWorkoutTemplate(WorkoutTemplate(id: "w", name: "Push v2", origin: .user))
    let workout = try #require(try await workouts.workoutTemplate(byId: "w"))
    #expect(workout.name == "Push v2")
    #expect(workout.isFavorite)
    #expect(workout.customRest)
    #expect(workout.origin == .generated)
    try await workouts.setWorkoutTemplateFavorite(id: "w", isFavorite: false)
    #expect(try await workouts.workoutTemplate(byId: "w")?.isFavorite == false)

    // Sleep.
    try await sleep.insertSleepEntry(
        SleepEntry(id: "s", startedAt: created, endedAt: created.addingTimeInterval(3600), sourceEventId: "ev-2"))
    try await sleep.updateSleepEntry(
        SleepEntry(id: "s", startedAt: created, endedAt: created.addingTimeInterval(7200), quality: 4))
    let entry = try #require(try await sleep.sleepEntry(byId: "s"))
    #expect(entry.endedAt == created.addingTimeInterval(7200))
    #expect(entry.quality == 4)
    #expect(entry.sourceEventId == "ev-2")
}

@Test("SwiftData: updates keep favorite, origin, createdAt, sourceEventId, customRest")
func swiftDataEditKeepsProtectedFields() async throws {
    let s = try swiftDataStore()
    try await editKeepsProtectedFields(meals: s, templates: s, workouts: s, sleep: s)
}

@Test("In-memory double behaves the same as SwiftData on edits")
func inMemoryEditKeepsProtectedFields() async throws {
    try await editKeepsProtectedFields(
        meals: InMemoryMealStore(), templates: InMemoryMealTemplateStore(),
        workouts: InMemoryWorkoutTemplateStore(), sleep: InMemorySleepStore())
}

// MARK: - TST-1: the double is now an upsert with tombstones and normalized children

private func upsertAndTombstones(meals: any MealStore) async throws {
    let item = MealItem(id: "i", mealId: "m", foodId: "f", amount: 1, kcal: 100, protein: 1, carbs: 1, fat: 1)
    try await meals.insertMeal(Meal(id: "m", date: 20260101, name: "A", items: [item]))
    try await meals.insertMeal(Meal(id: "m", date: 20260101, name: "B", items: [item]))   // same id
    #expect(try await meals.allMeals().count == 1)                                        // upsert, no duplicate
    #expect(try await meals.allMeals().first?.name == "B")
    #expect(try await meals.mealItems(byMealId: "m").count == 1)

    try await meals.deleteMeal(id: "m")
    #expect(try await meals.allMeals().isEmpty)
    #expect(try await meals.mealItems(byMealId: "m").isEmpty)                             // children go too
    try await meals.insertMeal(Meal(id: "m", date: 20260101, name: "C"))                  // revive
    #expect(try await meals.allMeals().first?.name == "C")
}

@Test("SwiftData and the in-memory double both upsert, tombstone and revive")
func upsertParity() async throws {
    try await upsertAndTombstones(meals: try swiftDataStore())
    try await upsertAndTombstones(meals: InMemoryMealStore())
}

// MARK: - DATA-4: ranges use the meal's own date, not createdAt

private func rangeUsesMealDate(_ meals: any MealStore) async throws {
    // Logged "today" (createdAt) but belongs to Jan 1.
    let createdToday = Date(timeIntervalSince1970: 1_780_000_000)
    try await meals.insertMeal(Meal(id: "old", date: 20260101, name: "Yesterday's dinner", createdAt: createdToday))
    try await meals.insertMeal(Meal(id: "new", date: 20260102, name: "Today", createdAt: createdToday))

    let c = Calendar.current
    let start = c.date(from: DateComponents(year: 2026, month: 1, day: 2))!
    let end = c.date(from: DateComponents(year: 2026, month: 1, day: 3))!       // exclusive boundary
    let inRange = try await meals.mealsInRange(start: start, end: end)
    #expect(inRange.map(\.id) == ["new"])

    // createdAt is irrelevant: a range around createdAt finds neither.
    let far = try await meals.mealsInRange(
        start: createdToday.addingTimeInterval(-3600), end: createdToday.addingTimeInterval(3600))
    #expect(far.isEmpty)
}

@Test("mealsInRange filters on the meal's date, not createdAt")
func mealsInRangeUsesDate() async throws {
    try await rangeUsesMealDate(try swiftDataStore())
    try await rangeUsesMealDate(InMemoryMealStore())
}

@Test("mealsInRange joins items for many meals in one pass")
func mealsInRangeJoinsItems() async throws {
    let store = try swiftDataStore()
    for n in 0..<25 {
        let id = "m\(n)"
        let items = (0..<3).map {
            MealItem(id: "\(id)-\($0)", mealId: id, foodId: "f", amount: 1, kcal: 10, protein: 0, carbs: 0, fat: 0)
        }
        try await store.insertMeal(Meal(id: id, date: 20260105, name: id, items: items))
    }
    let start = Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 5))!
    let end = Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 6))!
    let meals = try await store.mealsInRange(start: start, end: end)
    #expect(meals.count == 25)
    #expect(meals.allSatisfy { $0.items.count == 3 })
    #expect(meals.allSatisfy { m in m.items.allSatisfy { $0.mealId == m.id } })   // grouped to the right parent
}

// MARK: - DATA-5: tombstones are filtered before the limit

private func recentIgnoresTombstones(meals: any MealStore, sleep: any SleepStore) async throws {
    for n in 0..<8 {
        try await meals.insertMeal(Meal(id: "m\(n)", date: 20260101, name: "m\(n)",
                                        createdAt: day1.addingTimeInterval(Double(n))))
        try await sleep.insertSleepEntry(
            SleepEntry(id: "s\(n)", startedAt: day1.addingTimeInterval(Double(n) * 86_400),
                       endedAt: day1.addingTimeInterval(Double(n) * 86_400 + 3600)))
    }
    // Delete the 3 newest of each.
    for n in 5..<8 {
        try await meals.deleteMeal(id: "m\(n)")
        try await sleep.deleteSleepEntry(id: "s\(n)")
    }
    // limit 5: the old code fetched the 5 newest (all tombstones but 2) and then
    // filtered, returning 2. Now it returns the 5 newest LIVE rows.
    #expect(try await meals.recentMeals(limit: 5).map(\.id) == ["m4", "m3", "m2", "m1", "m0"])
    #expect(try await sleep.recentSleepEntries(limit: 5).map(\.id) == ["s4", "s3", "s2", "s1", "s0"])
}

@Test("recent* returns `limit` live rows even when the newest are deleted")
func recentFiltersBeforeLimit() async throws {
    let s = try swiftDataStore()
    try await recentIgnoresTombstones(meals: s, sleep: s)
    try await recentIgnoresTombstones(meals: InMemoryMealStore(), sleep: InMemorySleepStore())
}

@Test("workout sessions: recent honours the limit after tombstones")
func recentSessionsFilterBeforeLimit() async throws {
    let s = try swiftDataStore()
    for n in 0..<6 {
        try await s.insertWorkoutSession(
            WorkoutSession(id: "w\(n)", startedAt: day1.addingTimeInterval(Double(n))))
    }
    try await s.deleteWorkoutSession(id: "w5")
    try await s.deleteWorkoutSession(id: "w4")
    #expect(try await s.recentWorkoutSessions(limit: 3).map(\.id) == ["w3", "w2", "w1"])
}

@Test("purgeTombstones removes old tombstones of every kind")
func purgeAcrossTables() async throws {
    let s = try swiftDataStore()
    try await s.insertMeal(Meal(id: "m", date: 20260101, name: "x"))
    try await s.deleteMeal(id: "m")
    try await s.purgeTombstones(olderThan: Date.now.addingTimeInterval(60))
    let ctx = ModelContext(s.modelContainer)
    #expect(try ctx.fetch(FetchDescriptor<SDMeal>()).isEmpty)
}

// MARK: - Body weight: ranged fetch (PERF-4)

@Test("bodyWeightEntriesInRange is bounded and excludes tombstones")
func bodyWeightRange() async throws {
    let s = try swiftDataStore()
    for n in 0..<5 {
        try await s.insertBodyWeightEntry(
            BodyWeightEntry(id: "b\(n)", recordedAt: day1.addingTimeInterval(Double(n) * 86_400), kg: 80 + Double(n)))
    }
    try await s.deleteBodyWeightEntry(id: "b2")
    let got = try await s.bodyWeightEntriesInRange(
        start: day1.addingTimeInterval(86_400), end: day1.addingTimeInterval(4 * 86_400))
    #expect(got.map(\.id) == ["b1", "b3"])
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
        try await store.insertMeal(Meal(id: "m", date: 20260101, name: "Kept"))
    }
    let reopened = SwiftDataStore(modelContainer: try open())
    #expect(try await reopened.allMeals().map(\.name) == ["Kept"])
}
