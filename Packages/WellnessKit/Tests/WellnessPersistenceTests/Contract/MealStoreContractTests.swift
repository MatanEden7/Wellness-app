import Testing
import Foundation
import WellnessModels
import WellnessPersistence
import WellnessTestSupport

@Suite("MealStore contract")
struct MealStoreContractTests {

    private func item(_ id: String, meal: String = "m", kcal: Double = 100) -> MealItem {
        Fixture.mealItem(id: id, mealId: meal, kcal: kcal)
    }

    @Test("insert stores the meal with its items; every read method finds it", arguments: StoreBackend.allCases)
    func insertRoundTrips(backend: StoreBackend) async throws {
        let meals = try backend.makeStores().meals
        let meal = Fixture.meal(
            id: "m", date: dateInt(2026, 8, 20), name: "Lunch", note: "n",
            createdAt: at(2026, 8, 20, 12), loggedAt: at(2026, 8, 20, 13), sourceEventId: "ev",
            items: [item("i1", kcal: 330), item("i2", kcal: 20)])
        try await meals.insertMeal(meal)

        let stored = try #require(try await meals.meals(byDate: dateInt(2026, 8, 20)).first)
        #expect(stored.id == "m")
        #expect(stored.name == "Lunch")
        #expect(stored.note == "n")
        #expect(stored.createdAt == at(2026, 8, 20, 12))
        #expect(stored.loggedAt == at(2026, 8, 20, 13))
        #expect(stored.sourceEventId == "ev")
        #expect(Set(stored.items) == Set(meal.items))
        #expect(stored.totalKcal == 350)
        #expect(try await meals.allMeals().map(\.id) == ["m"])
        #expect(try await meals.recentMeals(limit: 5).map(\.id) == ["m"])
        #expect(Set(try await meals.mealItems(byMealId: "m")) == Set(meal.items))
    }

    @Test("insert of an existing id upserts instead of duplicating", arguments: StoreBackend.allCases)
    func insertUpserts(backend: StoreBackend) async throws {
        let meals = try backend.makeStores().meals
        try await meals.insertMeal(Fixture.meal(id: "m", name: "A", items: [item("i")]))
        try await meals.insertMeal(Fixture.meal(id: "m", name: "B", items: [item("i")]))

        let all = try await meals.allMeals()
        #expect(all.count == 1)
        #expect(all.first?.name == "B")
        #expect(try await meals.mealItems(byMealId: "m").count == 1)
    }

    @Test("meals(byDate:) returns only that day's meals", arguments: StoreBackend.allCases)
    func byDateFilters(backend: StoreBackend) async throws {
        let meals = try backend.makeStores().meals
        try await meals.insertMeal(Fixture.meal(id: "a", date: dateInt(2026, 1, 1)))
        try await meals.insertMeal(Fixture.meal(id: "b", date: dateInt(2026, 1, 2)))
        try await meals.insertMeal(Fixture.meal(id: "c", date: dateInt(2026, 1, 2)))

        #expect(try await meals.meals(byDate: dateInt(2026, 1, 2)).map(\.id).sorted() == ["b", "c"])
        #expect(try await meals.meals(byDate: dateInt(2026, 1, 1)).map(\.id) == ["a"])
        #expect(try await meals.meals(byDate: dateInt(2026, 1, 3)).isEmpty)
    }

    @Test("update edits name, note, date and loggedAt but keeps createdAt, the event link and the items",
          arguments: StoreBackend.allCases)
    func updateKeepsProtectedFields(backend: StoreBackend) async throws {
        let meals = try backend.makeStores().meals
        let created = at(2026, 1, 1, 8)
        let logged = at(2026, 1, 1, 9)
        try await meals.insertMeal(Fixture.meal(
            id: "m", date: dateInt(2026, 1, 1), name: "Lunch", createdAt: created,
            loggedAt: logged, sourceEventId: "ev-1", items: [item("i")]))

        // A caller rebuilding the model from scratch, as the old editor did.
        try await meals.updateMeal(Fixture.meal(
            id: "m", date: dateInt(2026, 1, 2), name: "Late lunch", note: "n",
            createdAt: at(2030, 1, 1), loggedAt: logged.addingTimeInterval(60)))

        let stored = try #require(try await meals.allMeals().first)
        #expect(stored.name == "Late lunch")
        #expect(stored.note == "n")
        #expect(stored.date == dateInt(2026, 1, 2))
        #expect(stored.loggedAt == logged.addingTimeInterval(60))   // the time IS editable
        #expect(stored.createdAt == created)                        // ...createdAt is not
        #expect(stored.sourceEventId == "ev-1")                     // ...nor the event link
        #expect(stored.items.map(\.id) == ["i"])                    // update never touches items
    }

    @Test("update of an id that does not exist stores nothing", arguments: StoreBackend.allCases)
    func updateOfMissingIsNoOp(backend: StoreBackend) async throws {
        let meals = try backend.makeStores().meals
        try await meals.updateMeal(Fixture.meal(id: "ghost"))
        #expect(try await meals.allMeals().isEmpty)
    }

    @Test("delete hides the meal from every read method and removes its items", arguments: StoreBackend.allCases)
    func deleteHidesMealAndChildren(backend: StoreBackend) async throws {
        let meals = try backend.makeStores().meals
        let day = dateInt(2026, 1, 5)
        try await meals.insertMeal(Fixture.meal(id: "gone", date: day, items: [item("gi", meal: "gone")]))
        try await meals.insertMeal(Fixture.meal(id: "kept", date: day, items: [item("ki", meal: "kept")]))

        try await meals.deleteMeal(id: "gone")

        #expect(try await meals.allMeals().map(\.id) == ["kept"])
        #expect(try await meals.meals(byDate: day).map(\.id) == ["kept"])
        #expect(try await meals.recentMeals(limit: 10).map(\.id) == ["kept"])
        #expect(try await meals.mealsInRange(start: at(2026, 1, 5, 0), end: at(2026, 1, 6, 0)).map(\.id) == ["kept"])
        #expect(try await meals.mealItems(byMealId: "gone").isEmpty)
        #expect(try await meals.mealItems(byMealId: "kept").map(\.id) == ["ki"])
    }

    @Test("re-inserting a deleted meal id revives it", arguments: StoreBackend.allCases)
    func reinsertRevives(backend: StoreBackend) async throws {
        let meals = try backend.makeStores().meals
        try await meals.insertMeal(Fixture.meal(id: "m", name: "A", items: [item("i")]))
        try await meals.deleteMeal(id: "m")
        try await meals.insertMeal(Fixture.meal(id: "m", name: "C"))

        let all = try await meals.allMeals()
        #expect(all.count == 1)
        #expect(all.first?.name == "C")
    }

    @Test("recentMeals returns `limit` live meals newest first, even when the newest are deleted",
          arguments: StoreBackend.allCases)
    func recentFiltersBeforeLimit(backend: StoreBackend) async throws {
        let meals = try backend.makeStores().meals
        for n in 0..<8 {
            try await meals.insertMeal(Fixture.meal(
                id: "m\(n)", createdAt: at(2026, 1, 1).addingTimeInterval(Double(n))))
        }
        for n in 5..<8 { try await meals.deleteMeal(id: "m\(n)") }

        // A fetch-then-filter implementation would take the 5 newest (3 of them
        // tombstones) and return only 2.
        #expect(try await meals.recentMeals(limit: 5).map(\.id) == ["m4", "m3", "m2", "m1", "m0"])
        #expect(try await meals.recentMeals(limit: 2).map(\.id) == ["m4", "m3"])
    }

    @Test("mealItems returns only the items of the requested meal", arguments: StoreBackend.allCases)
    func mealItemsScopedToMeal(backend: StoreBackend) async throws {
        let meals = try backend.makeStores().meals
        try await meals.insertMeal(Fixture.meal(id: "a", items: [item("a1", meal: "a"), item("a2", meal: "a")]))
        try await meals.insertMeal(Fixture.meal(id: "b", items: [item("b1", meal: "b")]))

        #expect(try await meals.mealItems(byMealId: "a").map(\.id).sorted() == ["a1", "a2"])
        #expect(try await meals.mealItems(byMealId: "b").map(\.id) == ["b1"])
        #expect(try await meals.mealItems(byMealId: "none").isEmpty)
    }

    @Test("insertMealItem adds an item that the meal then carries", arguments: StoreBackend.allCases)
    func insertMealItemAttaches(backend: StoreBackend) async throws {
        let meals = try backend.makeStores().meals
        try await meals.insertMeal(Fixture.meal(id: "m", items: [item("i1", kcal: 100)]))
        try await meals.insertMealItem(item("i2", kcal: 50))

        #expect(try await meals.mealItems(byMealId: "m").map(\.id).sorted() == ["i1", "i2"])
        #expect(try await meals.allMeals().first?.totalKcal == 150)
    }

    @Test("insertMealItem of an existing id upserts instead of duplicating", arguments: StoreBackend.allCases)
    func insertMealItemUpserts(backend: StoreBackend) async throws {
        let meals = try backend.makeStores().meals
        try await meals.insertMeal(Fixture.meal(id: "m", items: [item("i", kcal: 100)]))
        try await meals.insertMealItem(item("i", kcal: 70))

        let items = try await meals.mealItems(byMealId: "m")
        #expect(items.count == 1)
        #expect(items.first?.kcal == 70)
    }

    @Test("updateMealItem rewrites one item and leaves its siblings", arguments: StoreBackend.allCases)
    func updateMealItemRewrites(backend: StoreBackend) async throws {
        let meals = try backend.makeStores().meals
        try await meals.insertMeal(Fixture.meal(id: "m", items: [item("i1", kcal: 100), item("i2", kcal: 200)]))

        var edited = item("i1", kcal: 100)
        edited.amount = 2.5
        edited.kcal = 250
        try await meals.updateMealItem(edited)

        let items = try await meals.mealItems(byMealId: "m")
        #expect(items.first { $0.id == "i1" }?.amount == 2.5)
        #expect(items.first { $0.id == "i1" }?.kcal == 250)
        #expect(items.first { $0.id == "i2" }?.kcal == 200)
        #expect(try await meals.allMeals().first?.totalKcal == 450)
    }

    @Test("updateMealItem of an id that does not exist stores nothing", arguments: StoreBackend.allCases)
    func updateMealItemOfMissingIsNoOp(backend: StoreBackend) async throws {
        let meals = try backend.makeStores().meals
        try await meals.insertMeal(Fixture.meal(id: "m"))
        try await meals.updateMealItem(item("ghost"))
        #expect(try await meals.mealItems(byMealId: "m").isEmpty)
    }

    @Test("deleteMealItem removes one item from the item list and from its meal", arguments: StoreBackend.allCases)
    func deleteMealItemRemoves(backend: StoreBackend) async throws {
        let meals = try backend.makeStores().meals
        try await meals.insertMeal(Fixture.meal(id: "m", items: [item("i1", kcal: 100), item("i2", kcal: 200)]))

        try await meals.deleteMealItem(id: "i1")

        #expect(try await meals.mealItems(byMealId: "m").map(\.id) == ["i2"])
        #expect(try await meals.allMeals().first?.items.map(\.id) == ["i2"])
        #expect(try await meals.allMeals().first?.totalKcal == 200)
    }

    @Test("mealsInRange files meals by their own date: start day in, end day out at midnight, in otherwise",
          arguments: StoreBackend.allCases)
    func rangeBoundaries(backend: StoreBackend) async throws {
        let meals = try backend.makeStores().meals
        for (id, day) in [("a", 1), ("b", 2), ("c", 3), ("d", 4)] {
            try await meals.insertMeal(Fixture.meal(id: id, date: dateInt(2026, 1, day)))
        }
        func ids(_ start: Date, _ end: Date) async throws -> [String] {
            try await meals.mealsInRange(start: start, end: end).map(\.id).sorted()
        }

        // end exactly on a day boundary is exclusive; start's day is inclusive.
        #expect(try await ids(at(2026, 1, 2, 0), at(2026, 1, 4, 0)) == ["b", "c"])
        // a start mid-day still includes that day; an end mid-day includes its day.
        #expect(try await ids(at(2026, 1, 2, 18), at(2026, 1, 3, 12)) == ["b", "c"])
        // an empty window.
        #expect(try await ids(at(2026, 1, 2, 0), at(2026, 1, 2, 0)).isEmpty)
        // nothing in range.
        #expect(try await ids(at(2027, 1, 1, 0), at(2027, 1, 2, 0)).isEmpty)
    }

    @Test("mealsInRange ignores createdAt and carries each meal's items", arguments: StoreBackend.allCases)
    func rangeUsesMealDateNotCreatedAt(backend: StoreBackend) async throws {
        let meals = try backend.makeStores().meals
        // Logged "today" (createdAt) but belongs to Jan 1.
        let createdToday = at(2026, 6, 1)
        try await meals.insertMeal(Fixture.meal(
            id: "old", date: dateInt(2026, 1, 1), createdAt: createdToday, items: [item("oi", meal: "old")]))
        try await meals.insertMeal(Fixture.meal(
            id: "new", date: dateInt(2026, 1, 2), createdAt: createdToday, items: [item("ni", meal: "new")]))

        let inRange = try await meals.mealsInRange(start: at(2026, 1, 2, 0), end: at(2026, 1, 3, 0))
        #expect(inRange.map(\.id) == ["new"])
        #expect(inRange.first?.items.map(\.id) == ["ni"])

        let aroundCreated = try await meals.mealsInRange(
            start: createdToday.addingTimeInterval(-3600), end: createdToday.addingTimeInterval(3600))
        #expect(aroundCreated.isEmpty)
    }

    @Test("meal(byId:) returns that meal with its items, and nil for a deleted or unknown id (PERF-1)",
          arguments: StoreBackend.allCases)
    func mealById(backend: StoreBackend) async throws {
        let meals = try backend.makeStores().meals
        let items = [Fixture.mealItem(id: "a-1", mealId: "a", kcal: 10, protein: 1, carbs: 1, fat: 1)]
        try await meals.insertMeal(Fixture.meal(id: "a", name: "A", items: items))
        try await meals.insertMeal(Fixture.meal(id: "b", name: "B"))

        let a = try #require(try await meals.meal(byId: "a"))
        #expect(a.name == "A")
        #expect(a.items.map(\.id) == ["a-1"])
        #expect(try await meals.meal(byId: "missing") == nil)
        try await meals.deleteMeal(id: "b")
        #expect(try await meals.meal(byId: "b") == nil)
    }
}
