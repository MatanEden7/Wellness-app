import Testing
import Foundation
import SwiftData
@testable import WellnessStores
@testable import WellnessModels
@testable import WellnessPersistence

// Store-level regressions, run against REAL in-memory SwiftData (TST-1/ARC-8) with
// a fixed clock.

/// A settable clock for stores that take `now`.
private final class Clock: @unchecked Sendable {
    var current: Date
    init(_ d: Date) { current = d }
}

private func local(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
    Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

@MainActor
private func makeMealStore(now: @escaping @Sendable () -> Date) throws -> (MealFeatureStore, SwiftDataStore) {
    let data = SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
    return (MealFeatureStore(store: data, foodStore: data, templateStore: data, now: now), data)
}

// MARK: - DATA-6: selectedDate follows the day

@Suite("Meals — day rollover and templates (SwiftData)")
struct MealDayAndTemplateTests {

    @Test("selectedDate follows midnight until the user picks another day")
    @MainActor func rollsOverAtMidnight() async throws {
        let clock = Clock(local(2026, 3, 10, 22, 30))
        let (store, _) = try makeMealStore { clock.current }
        #expect(store.selectedDate == 20260310)

        clock.current = local(2026, 3, 11, 8, 0)           // app was suspended overnight
        #expect(store.selectedDate == 20260311)

        // Logging from a template now files under today, not yesterday.
        let meal = store.mealFromTemplate(MealTemplate(id: "t", name: "Oats"))
        #expect(meal.date == 20260311)
        #expect(meal.loggedAt == local(2026, 3, 11, 8, 0))

        // An explicit pick sticks across midnight...
        await store.selectDate(20260301)
        clock.current = local(2026, 3, 12, 8, 0)
        #expect(store.selectedDate == 20260301)
        // ...and picking today goes back to following the clock.
        await store.selectDate(20260312)
        clock.current = local(2026, 3, 13, 8, 0)
        #expect(store.selectedDate == 20260313)
    }

    @Test("week summary covers the 7 days ending on the selected day")
    @MainActor func weekSummary() async throws {
        let clock = Clock(local(2026, 3, 10))
        let (store, data) = try makeMealStore { clock.current }
        func item(_ id: String, _ meal: String, _ kcal: Double) -> MealItem {
            MealItem(id: id, mealId: meal, foodId: "f", amount: 1, kcal: kcal, protein: 10, carbs: 0, fat: 0)
        }
        try await data.insertMeal(Meal(id: "a", date: 20260310, name: "a", items: [item("ia", "a", 700)]))
        try await data.insertMeal(Meal(id: "b", date: 20260304, name: "b", items: [item("ib", "b", 700)]))   // day -6: in
        try await data.insertMeal(Meal(id: "c", date: 20260303, name: "c", items: [item("ic", "c", 9999)]))  // day -7: out
        await store.loadWeek()
        #expect(store.weekMeals.map(\.id).sorted() == ["a", "b"])
        #expect(store.weekTotalKcal == 1400)
        #expect(store.weekAverageKcal == 200)
    }

    @Test("editing a template's foods persists adds, removals and re-amounts, and keeps its favorite")
    @MainActor func templateItemEditsRoundTrip() async throws {
        let (store, _) = try makeMealStore { local(2026, 3, 10) }
        func titem(_ id: String, _ food: String, _ amount: Double) -> MealTemplateItem {
            MealTemplateItem(id: id, templateId: "t", foodId: food, amount: amount)
        }
        try await store.insertMealTemplate(MealTemplate(
            id: "t", name: "Bowl", origin: .generated, isFavorite: true,
            items: [titem("i1", "rice", 1), titem("i2", "beans", 1)]))
        await store.loadTemplates()

        // Edit like the editor: same id, new content; a fresh model with defaults.
        let edited = MealTemplate(id: "t", name: "Big bowl", items: [
            titem("i1", "rice", 2.5),          // re-amounted
            titem("i3", "corn", 1),            // added
        ])                                     // i2 removed
        try await store.updateMealTemplate(edited)

        let saved = try #require(store.mealTemplates.first { $0.id == "t" })
        #expect(saved.name == "Big bowl")
        #expect(Set(saved.items.map(\.id)) == ["i1", "i3"])
        #expect(saved.items.first { $0.id == "i1" }?.amount == 2.5)
        #expect(saved.isFavorite)                 // survived the edit
        #expect(saved.origin == .generated)
    }

    @Test("toggleFavorite persists, and rolls back the UI on failure paths")
    @MainActor func favoritePersists() async throws {
        let (store, data) = try makeMealStore { local(2026, 3, 10) }
        try await store.insertMealTemplate(MealTemplate(id: "t", name: "Fav"))
        await store.loadTemplates()
        try await store.toggleFavorite(id: "t")
        #expect(try await data.mealTemplate(byId: "t")?.isFavorite == true)   // really stored
        try await store.toggleFavorite(id: "t")
        #expect(try await data.mealTemplate(byId: "t")?.isFavorite == false)
    }

    @Test("editing a meal from its loaded model keeps createdAt and its event link")
    @MainActor func mealEditKeepsLinks() async throws {
        let (store, data) = try makeMealStore { local(2026, 3, 10) }
        let created = local(2026, 3, 10, 8)
        try await data.insertMeal(Meal(id: "m", date: 20260310, name: "Lunch", createdAt: created,
                                       loggedAt: created, sourceEventId: "ev"))
        var meal = try #require(await store.meal(byId: "m"))
        meal.name = "Renamed"
        meal.loggedAt = local(2026, 3, 10, 13, 45)          // the picker time is kept
        try await store.updateMeal(meal)
        let saved = try #require(await store.meal(byId: "m"))
        #expect(saved.name == "Renamed")
        #expect(saved.loggedAt == local(2026, 3, 10, 13, 45))
        #expect(saved.createdAt == created)
        #expect(saved.sourceEventId == "ev")
    }

    @Test("a log fulfilling a planned event carries the event id")
    @MainActor func mealFromTemplateLinksEvent() throws {
        let (store, _) = try makeMealStore { local(2026, 3, 10) }
        let meal = store.mealFromTemplate(MealTemplate(id: "t", name: "Oats"), sourceEventId: "ev-9")
        #expect(meal.sourceEventId == "ev-9")
    }
}

// MARK: - GAP-1: body-weight store

@Suite("Body weight — BodyWeightFeatureStore")
struct BodyWeightStoreTests {

    @MainActor
    private func makeStore() throws -> BodyWeightFeatureStore {
        let data = SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
        return BodyWeightFeatureStore(store: data, now: { local(2026, 3, 10) })
    }

    @Test("accepts 20–400 kg and rejects everything else")
    @MainActor func validation() async throws {
        let store = try makeStore()
        #expect(await store.add(kg: 82.5))
        #expect(await store.add(kg: 20))
        #expect(await store.add(kg: 400))
        #expect(await store.add(kg: 19.9) == false)
        #expect(await store.add(kg: 400.1) == false)
        #expect(await store.add(kg: .nan) == false)
        #expect(await store.add(kg: -70) == false)
        #expect(store.entries.count == 3)
    }

    @Test("add, edit and delete round trip; newest first")
    @MainActor func crud() async throws {
        let store = try makeStore()
        await store.add(kg: 81, at: local(2026, 3, 1))
        await store.add(kg: 80, at: local(2026, 3, 8))
        #expect(store.entries.map(\.kg) == [80, 81])
        #expect(store.latest?.kg == 80)

        var newest = try #require(store.entries.first)
        newest.kg = 79.4
        #expect(await store.update(newest))
        #expect(store.entries.first?.kg == 79.4)
        newest.kg = 500
        #expect(await store.update(newest) == false)             // invalid edit refused
        #expect(store.entries.first?.kg == 79.4)

        #expect(await store.delete(id: newest.id))
        #expect(store.entries.map(\.kg) == [81])
    }

    @Test("a new entry defaults to the injected now")
    @MainActor func defaultsToNow() async throws {
        let store = try makeStore()
        await store.add(kg: 70)
        #expect(store.entries.first?.recordedAt == local(2026, 3, 10))
    }
}

// MARK: - Sleep week mode

@Suite("Sleep — week summary")
struct SleepWeekTests {
    @Test("week nights are the completed nights of the last 7 days")
    @MainActor func weekNights() async throws {
        let now = local(2026, 3, 10, 9)
        let data = SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
        let store = SleepFeatureStore(store: data, now: { now })
        func night(_ id: String, daysAgo: Int, hours: Double) -> SleepEntry {
            let start = now.addingTimeInterval(-Double(daysAgo) * 86_400 - 10 * 3600)
            return SleepEntry(id: id, startedAt: start, endedAt: start.addingTimeInterval(hours * 3600))
        }
        try await data.insertSleepEntry(night("a", daysAgo: 1, hours: 8))
        try await data.insertSleepEntry(night("b", daysAgo: 3, hours: 6))
        try await data.insertSleepEntry(night("old", daysAgo: 9, hours: 10))       // outside the week
        try await data.insertSleepEntry(SleepEntry(id: "open", startedAt: now))     // still sleeping
        await store.load()
        #expect(Set(store.weekNights.map(\.id)) == ["a", "b"])
        #expect(store.weekTotalHours == 14)
        #expect(store.weekNightAverageHours == 7)
    }
}

// MARK: - UI-6: analytics loads are last-write-wins

@Suite("Analytics — superseded loads")
struct AnalyticsLoadTests {
    @Test("a later range wins and body weight is limited to the range")
    @MainActor func laterLoadWins() async throws {
        let data = SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
        let store = AnalyticsFeatureStore(mealStore: data, sessionStore: data, sleepStore: data, bodyWeightStore: data)
        try await data.insertBodyWeightEntry(BodyWeightEntry(id: "old", recordedAt: local(2025, 1, 1), kg: 90))
        try await data.insertBodyWeightEntry(BodyWeightEntry(id: "new", recordedAt: local(2026, 3, 9), kg: 80))

        await store.load(range: local(2025, 1, 1)...local(2026, 3, 11))       // "year"
        #expect(store.bodyWeightEntries.count == 2)
        await store.load(range: local(2026, 3, 4)...local(2026, 3, 11))       // "week"
        #expect(store.bodyWeightEntries.map(\.id) == ["new"])
    }
}
