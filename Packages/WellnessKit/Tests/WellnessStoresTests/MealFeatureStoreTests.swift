import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
import WellnessServices
import WellnessDomain
@testable import WellnessStores

/// 08:00 and 23:30 of one day: day-dependent behaviour is asserted at both, so a store
/// that rolls the day over too early or too late fails one of them.
private func dayEdges(_ y: Int, _ m: Int, _ d: Int) -> [Date] {
    [at(y, m, d, 8), at(y, m, d, 23, 30)]
}

// MARK: - Meals

@Suite("Meals — MealFeatureStore")
struct MealStoreTests {

    @Test("dateInt round-trips today", arguments: dayEdges(2026, 3, 10))
    @MainActor func dateIntRoundTrip(now: Date) {
        let intVal = MealFeatureStore.dateInt(from: now)
        let back = MealFeatureStore.date(from: intVal)
        #expect(intVal == dateInt(2026, 3, 10))
        #expect(Calendar.wellnessGregorian.isDate(back, inSameDayAs: now))
    }

    @Test("load returns meals for selectedDate", arguments: dayEdges(2026, 3, 10))
    @MainActor func loadMealsForToday(now: Date) async throws {
        let h = try StoreHarness(now: now)
        let store = h.meals
        let today = store.selectedDate
        #expect(today == dateInt(2026, 3, 10))
        try await store.addMeal(Fixture.meal(id: "m1", date: today, name: "Breakfast"))
        #expect(store.todayMeals.count == 1)
        #expect(store.todayMeals.first?.name == "Breakfast")
    }

    @Test("meals on different date not in todayMeals")
    @MainActor func mealsFilteredByDate() async throws {
        let store = try StoreHarness().meals
        try await store.addMeal(Fixture.meal(id: "m1", date: 20200101, name: "Old Meal"))
        #expect(store.todayMeals.isEmpty)
    }

    @Test("selectDate switches loaded meals")
    @MainActor func selectDateSwitches() async throws {
        let store = try StoreHarness().meals
        try await store.addMeal(Fixture.meal(id: "m1", date: 20260101, name: "Jan Meal"))
        #expect(store.todayMeals.isEmpty)
        await store.selectDate(20260101)
        #expect(store.todayMeals.count == 1)
    }

    @Test("deleteMeal removes from todayMeals", arguments: dayEdges(2026, 3, 10))
    @MainActor func deleteMeal(now: Date) async throws {
        let h = try StoreHarness(now: now)
        let store = h.meals
        try await store.addMeal(Fixture.meal(id: "m1", date: store.selectedDate, name: "Lunch"))
        #expect(store.todayMeals.count == 1)
        try await store.deleteMeal(id: "m1")
        #expect(store.todayMeals.isEmpty)
        #expect(try await h.data.allMeals().isEmpty)   // really gone from storage, not just hidden
    }

    @Test("nutrition totals computed from todayMeals")
    @MainActor func nutritionTotals() async throws {
        let store = try StoreHarness().meals
        let items = [
            Fixture.mealItem(id: "i1", mealId: "m1", foodId: "f1", kcal: 200, protein: 20, carbs: 30, fat: 5),
            Fixture.mealItem(id: "i2", mealId: "m1", foodId: "f2", kcal: 100, protein: 10, carbs: 15, fat: 3),
        ]
        try await store.addMeal(Fixture.meal(id: "m1", date: store.selectedDate, name: "Lunch", items: items))
        #expect(store.totalKcal == 300)
        #expect(store.totalProtein == 30)
        #expect(store.totalCarbs == 45)
        #expect(store.totalFat == 8)
    }

    @Test("toggleFavorite flips isFavorite on template")
    @MainActor func toggleFavorite() async throws {
        let store = try StoreHarness().meals
        try await store.insertMealTemplate(Fixture.mealTemplate(id: "t1", name: "Fav", isFavorite: false))
        await store.loadTemplates()
        #expect(store.favoriteMealTemplates.isEmpty)
        try await store.toggleFavorite(id: "t1")
        #expect(store.favoriteMealTemplates.count == 1)
        try await store.toggleFavorite(id: "t1")
        #expect(store.favoriteMealTemplates.isEmpty)
    }

    @Test("foods CRUD through feature store")
    @MainActor func foodsCRUD() async throws {
        let store = try StoreHarness().meals
        try await store.insertFood(Fixture.food(id: "f1", name: "Rice"))
        await store.loadFoods()
        #expect(store.food(byId: "f1")?.name == "Rice")
        try await store.deleteFood(id: "f1")
        #expect(store.food(byId: "f1") == nil)
    }

    @Test("updateFood rewrites the stored food and refreshes the loaded list")
    @MainActor func updateFood() async throws {
        let h = try StoreHarness()
        let store = h.meals
        try await store.insertFood(Fixture.food(id: "f1", name: "Rice", kcal: 130))
        try await store.updateFood(Fixture.food(id: "f1", name: "Brown rice", kcal: 112))

        #expect(store.food(byId: "f1")?.name == "Brown rice")
        #expect(store.food(byId: "f1")?.kcalPerUnit == 112)
        #expect(store.foods.count == 1)
        #expect(try await h.data.food(byId: "f1")?.name == "Brown rice")   // persisted, not just in memory
    }

    // MARK: Meal items

    @Test("addMealItem adds to a logged meal and moves the totals")
    @MainActor func addMealItem() async throws {
        let store = try StoreHarness().meals
        let today = store.selectedDate
        try await store.addMeal(Fixture.meal(id: "m1", date: today, items: [
            Fixture.mealItem(id: "i1", kcal: 200, protein: 20, carbs: 30, fat: 5)]))
        #expect(store.totalKcal == 200)

        try await store.addMealItem(Fixture.mealItem(id: "i2", kcal: 100, protein: 10, carbs: 15, fat: 3))

        #expect(store.todayMeals.first?.items.map(\.id).sorted() == ["i1", "i2"])
        #expect(store.totalKcal == 300)
        #expect(store.totalProtein == 30)
        #expect(store.totalCarbs == 45)
        #expect(store.totalFat == 8)
    }

    @Test("updateMealItem rewrites one item and moves the totals")
    @MainActor func updateMealItem() async throws {
        let store = try StoreHarness().meals
        try await store.addMeal(Fixture.meal(id: "m1", date: store.selectedDate, items: [
            Fixture.mealItem(id: "i1", amount: 1, kcal: 200), Fixture.mealItem(id: "i2", kcal: 100)]))

        try await store.updateMealItem(Fixture.mealItem(id: "i1", amount: 2, kcal: 400))

        let items = try #require(store.todayMeals.first?.items)
        #expect(items.first { $0.id == "i1" }?.amount == 2)
        #expect(items.first { $0.id == "i1" }?.kcal == 400)
        #expect(store.totalKcal == 500)
    }

    @Test("deleteMealItem removes one item and moves the totals")
    @MainActor func deleteMealItem() async throws {
        let store = try StoreHarness().meals
        try await store.addMeal(Fixture.meal(id: "m1", date: store.selectedDate, items: [
            Fixture.mealItem(id: "i1", kcal: 200), Fixture.mealItem(id: "i2", kcal: 100)]))

        try await store.deleteMealItem(id: "i1")

        #expect(store.todayMeals.first?.items.map(\.id) == ["i2"])
        #expect(store.totalKcal == 100)
    }

    // MARK: Meal templates

    @Test("deleteMealTemplate removes it from the list and from storage, items included")
    @MainActor func deleteMealTemplate() async throws {
        let h = try StoreHarness()
        let store = h.meals
        try await store.insertMealTemplate(Fixture.mealTemplate(id: "gone", items: [
            Fixture.mealTemplateItem(id: "gi", templateId: "gone")]))
        try await store.insertMealTemplate(Fixture.mealTemplate(id: "kept"))
        #expect(store.mealTemplates.count == 2)

        try await store.deleteMealTemplate(id: "gone")

        #expect(store.mealTemplates.map(\.id) == ["kept"])
        #expect(try await h.data.mealTemplate(byId: "gone") == nil)
        #expect(try await h.data.mealTemplateItems(byTemplateId: "gone").isEmpty)
        await store.loadTemplates()
        #expect(store.mealTemplates.map(\.id) == ["kept"])   // does not come back on reload
    }

    // MARK: Week totals

    @Test("week totals sum kcal, protein, carbs and fat over the 7 days ending on the selected day")
    @MainActor func weekTotals() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10))
        func meal(_ id: String, _ day: Int, p: Double, c: Double, f: Double) -> Meal {
            Fixture.meal(id: id, date: dateInt(2026, 3, day), items: [
                Fixture.mealItem(id: "\(id)-i", mealId: id, kcal: 100, protein: p, carbs: c, fat: f)])
        }
        try await h.data.insertMeal(meal("today", 10, p: 30, c: 40, f: 5))
        try await h.data.insertMeal(meal("sixAgo", 4, p: 20, c: 10, f: 7))
        try await h.data.insertMeal(meal("sevenAgo", 3, p: 999, c: 999, f: 999))   // outside the window

        await h.meals.loadWeek()

        #expect(h.meals.weekTotalKcal == 200)
        #expect(h.meals.weekTotalProtein == 50)
        #expect(h.meals.weekTotalCarbs == 50)
        #expect(h.meals.weekTotalFat == 12)
    }

    // MARK: Error paths

    @Test("attempt raises didFail when the action throws, and a failed add leaves the loaded meals alone")
    @MainActor func attemptReportsFailure() async throws {
        let h = try StoreHarness()
        let store = h.flakyMeals()
        try await store.addMeal(Fixture.meal(id: "m1", date: store.selectedDate))
        #expect(store.didFail == false)

        h.flaky.failing = true
        await store.attempt("add meal") {
            try await store.addMeal(Fixture.meal(id: "m2", date: store.selectedDate))
        }

        #expect(store.didFail)
        #expect(store.todayMeals.map(\.id) == ["m1"])
        h.flaky.failing = false
        #expect(try await h.data.allMeals().map(\.id) == ["m1"])   // the failed write left no trace
    }

    @Test("attempt does not raise didFail when the action succeeds")
    @MainActor func attemptSucceeds() async throws {
        let store = try StoreHarness().meals
        await store.attempt("add meal") {
            try await store.addMeal(Fixture.meal(id: "m1", date: store.selectedDate))
        }
        #expect(store.didFail == false)
        #expect(store.todayMeals.count == 1)
    }

    @Test("a failed load raises didFail and keeps what was already loaded")
    @MainActor func failedLoadKeepsState() async throws {
        let h = try StoreHarness()
        let store = h.flakyMeals()
        try await store.addMeal(Fixture.meal(id: "m1", date: store.selectedDate))

        h.flaky.failing = true
        await store.load()

        #expect(store.didFail)
        #expect(store.todayMeals.map(\.id) == ["m1"])
        #expect(store.isLoading == false)
    }

    @Test("deleteMeal puts the meal back and raises didFail when the delete fails")
    @MainActor func failedDeleteRestoresMeal() async throws {
        let h = try StoreHarness()
        let store = h.flakyMeals()
        try await store.addMeal(Fixture.meal(id: "m1", date: store.selectedDate))

        h.flaky.failing = true
        await #expect(throws: InjectedFailure.self) { try await store.deleteMeal(id: "m1") }

        #expect(store.todayMeals.map(\.id) == ["m1"])   // the row is still stored; the UI shows it
        #expect(store.didFail)
        h.flaky.failing = false
        #expect(try await h.data.allMeals().map(\.id) == ["m1"])
    }

    @Test("a failed food, template or range load raises didFail and returns nothing new")
    @MainActor func failedSecondaryLoads() async throws {
        let h = try StoreHarness()
        let store = h.flakyMeals()
        try await store.insertFood(Fixture.food(id: "f1"))
        try await store.insertMealTemplate(Fixture.mealTemplate(id: "t1"))

        h.flaky.failing = true
        await store.loadFoods()
        #expect(store.didFail)
        store.didFail = false
        await store.loadTemplates()
        #expect(store.didFail)
        store.didFail = false
        let range = await store.mealsInRange(start: at(2026, 3, 1, 0), end: at(2026, 3, 11, 0))
        #expect(range.isEmpty)
        #expect(store.didFail)

        #expect(store.foods.map(\.id) == ["f1"])               // unchanged
        #expect(store.mealTemplates.map(\.id) == ["t1"])
    }

    @Test("toggleFavorite persists the new value")
    @MainActor func favoritePersists() async throws {
        let h = try StoreHarness()
        try await h.meals.insertMealTemplate(Fixture.mealTemplate(id: "t", name: "Fav"))
        await h.meals.loadTemplates()
        try await h.meals.toggleFavorite(id: "t")
        #expect(try await h.data.mealTemplate(byId: "t")?.isFavorite == true)   // really stored
        try await h.meals.toggleFavorite(id: "t")
        #expect(try await h.data.mealTemplate(byId: "t")?.isFavorite == false)
    }

    @Test("toggleFavorite rolls the UI back when the save fails")
    @MainActor func favoriteRollsBackOnFailure() async throws {
        let h = try StoreHarness()
        let store = h.flakyMeals()
        try await store.insertMealTemplate(Fixture.mealTemplate(id: "t", name: "Fav"))
        await store.loadTemplates()

        h.flaky.failing = true
        await #expect(throws: InjectedFailure.self) { try await store.toggleFavorite(id: "t") }

        #expect(store.mealTemplates.first?.isFavorite == false)   // the optimistic flip was undone
        #expect(store.favoriteMealTemplates.isEmpty)
        #expect(store.didFail)
        h.flaky.failing = false
        #expect(try await h.data.mealTemplate(byId: "t")?.isFavorite == false)
    }
}

// MARK: - Day rollover and templates

@Suite("Meals — day rollover and templates (SwiftData)")
struct MealDayAndTemplateTests {

    @Test("selectedDate follows midnight until the user picks another day")
    @MainActor func rollsOverAtMidnight() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 22, 30))
        let store = h.meals
        #expect(store.selectedDate == 20260310)

        h.clock.now = at(2026, 3, 11, 8, 0)           // app was suspended overnight
        #expect(store.selectedDate == 20260311)

        // Logging from a template now files under today, not yesterday.
        let meal = store.mealFromTemplate(Fixture.mealTemplate(id: "t", name: "Oats"))
        #expect(meal.date == 20260311)
        #expect(meal.loggedAt == at(2026, 3, 11, 8, 0))

        // An explicit pick sticks across midnight...
        await store.selectDate(20260301)
        h.clock.now = at(2026, 3, 12, 8, 0)
        #expect(store.selectedDate == 20260301)
        // ...and picking today goes back to following the clock.
        await store.selectDate(20260312)
        h.clock.now = at(2026, 3, 13, 8, 0)
        #expect(store.selectedDate == 20260313)
    }

    @Test("week summary covers the 7 days ending on the selected day")
    @MainActor func weekSummary() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10))
        func item(_ id: String, _ meal: String, _ kcal: Double) -> MealItem {
            Fixture.mealItem(id: id, mealId: meal, kcal: kcal, protein: 10, carbs: 0, fat: 0)
        }
        try await h.data.insertMeal(Fixture.meal(id: "a", date: 20260310, name: "a", items: [item("ia", "a", 700)]))
        try await h.data.insertMeal(Fixture.meal(id: "b", date: 20260304, name: "b", items: [item("ib", "b", 700)]))   // day -6: in
        try await h.data.insertMeal(Fixture.meal(id: "c", date: 20260303, name: "c", items: [item("ic", "c", 9999)]))  // day -7: out
        await h.meals.loadWeek()
        #expect(h.meals.weekMeals.map(\.id).sorted() == ["a", "b"])
        #expect(h.meals.weekTotalKcal == 1400)
        #expect(h.meals.weekAverageKcal == 200)
    }

    @Test("editing a template's foods persists adds, removals and re-amounts, and keeps its favorite")
    @MainActor func templateItemEditsRoundTrip() async throws {
        let store = try StoreHarness().meals
        func titem(_ id: String, _ food: String, _ amount: Double) -> MealTemplateItem {
            Fixture.mealTemplateItem(id: id, templateId: "t", foodId: food, amount: amount)
        }
        try await store.insertMealTemplate(Fixture.mealTemplate(
            id: "t", name: "Bowl", origin: .generated, isFavorite: true,
            items: [titem("i1", "rice", 1), titem("i2", "beans", 1)]))
        await store.loadTemplates()

        // Edit like the editor: same id, new content; a fresh model with defaults.
        let edited = Fixture.mealTemplate(id: "t", name: "Big bowl", items: [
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

    @Test("editing a meal from its loaded model keeps createdAt and its event link")
    @MainActor func mealEditKeepsLinks() async throws {
        let h = try StoreHarness()
        let created = at(2026, 3, 10, 8)
        try await h.data.insertMeal(Fixture.meal(
            id: "m", date: 20260310, name: "Lunch", createdAt: created, loggedAt: created, sourceEventId: "ev"))
        var meal = try #require(await h.meals.meal(byId: "m"))
        meal.name = "Renamed"
        meal.loggedAt = at(2026, 3, 10, 13, 45)          // the picker time is kept
        try await h.meals.updateMeal(meal)
        let saved = try #require(await h.meals.meal(byId: "m"))
        #expect(saved.name == "Renamed")
        #expect(saved.loggedAt == at(2026, 3, 10, 13, 45))
        #expect(saved.createdAt == created)
        #expect(saved.sourceEventId == "ev")
    }

    @Test("a log fulfilling a planned event carries the event id")
    @MainActor func mealFromTemplateLinksEvent() throws {
        let store = try StoreHarness().meals
        let meal = store.mealFromTemplate(Fixture.mealTemplate(id: "t", name: "Oats"), sourceEventId: "ev-9")
        #expect(meal.sourceEventId == "ev-9")
    }
}

// MARK: - General

@Suite("General — date utilities and store init")
struct GeneralStoreTests {

    @Test("dateInt produces YYYYMMDD format", arguments: dayEdges(2026, 8, 28))
    @MainActor func dateIntFormat(date: Date) {
        #expect(MealFeatureStore.dateInt(from: date) == 20260828)
    }

    @Test("dateInt handles single-digit month and day", arguments: dayEdges(2026, 1, 5))
    @MainActor func dateIntSingleDigit(date: Date) {
        #expect(MealFeatureStore.dateInt(from: date) == 20260105)
    }

    @Test("date(from:) reconstructs correct date")
    @MainActor func dateFromInt() {
        let date = MealFeatureStore.date(from: 20260315)
        let cal = Calendar.wellnessGregorian
        #expect(cal.component(.year, from: date) == 2026)
        #expect(cal.component(.month, from: date) == 3)
        #expect(cal.component(.day, from: date) == 15)
    }

    @Test("MealFeatureStore init sets selectedDate to today", arguments: dayEdges(2026, 3, 10))
    @MainActor func mealStoreInitDate(now: Date) throws {
        let store = try StoreHarness(now: now).meals
        #expect(store.selectedDate == 20260310)
    }
}

// MARK: - Faster logging

@Suite("Meals — log again and recent foods")
@MainActor
struct MealQuickLogTests {
    @Test("a copied meal is dated today, gets new ids and no planned-event link")
    func copyForTodayIsFresh() throws {
        let store = try StoreHarness(now: at(2026, 3, 10, 9)).meals
        let original = Fixture.meal(
            id: "old", date: dateInt(2026, 3, 8), name: "Oats", sourceEventId: "ev",
            items: [Fixture.mealItem(id: "i1", mealId: "old", foodId: "oats", amount: 0.8, kcal: 300)])
        let copy = store.copyForToday(original)
        #expect(copy.id != "old")
        #expect(copy.date == 20260310)
        #expect(copy.sourceEventId == nil)
        #expect(copy.name == "Oats")
        #expect(copy.loggedAt == at(2026, 3, 10, 9))
        #expect(copy.items.count == 1)
        #expect(copy.items[0].id != "i1")
        #expect(copy.items[0].mealId == copy.id)
        #expect(copy.items[0].foodId == "oats")
        #expect(copy.items[0].amount == 0.8)
        #expect(copy.items[0].kcal == 300)
    }

    @Test("recent foods come from the last 90 days and only known foods")
    func recentFoodsWindow() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 12))
        let store = h.meals
        try await store.insertFood(Fixture.food(id: "egg", name: "Egg"))
        try await store.insertFood(Fixture.food(id: "rice", name: "Rice"))
        func meal(_ id: String, _ day: Int, _ foods: [String]) -> Meal {
            Fixture.meal(id: id, date: dateInt(2026, day > 10 ? 2 : 3, day), loggedAt: nil,
                         items: foods.enumerated().map { Fixture.mealItem(id: "\(id)-\($0.offset)", mealId: id, foodId: $0.element) })
        }
        try await store.addMeal(meal("a", 9, ["egg", "gone"]))
        try await store.addMeal(meal("b", 10, ["egg", "rice"]))
        // 1 December: outside the 90-day window.
        try await store.addMeal(Fixture.meal(id: "c", date: dateInt(2025, 12, 1), loggedAt: nil,
                                             items: [Fixture.mealItem(id: "c-0", mealId: "c", foodId: "rice"),
                                                     Fixture.mealItem(id: "c-1", mealId: "c", foodId: "rice")]))
        let recent = await store.recentFoods()
        #expect(recent.map(\.foodId) == ["egg", "rice"])
    }
}

// MARK: - Copy a day / a meal (F2)

@Suite("Meals — copy a day / a meal")
@MainActor
struct MealCopyTests {
    private func breakfast(id: String = "b", day: Int = 8) -> Meal {
        Fixture.meal(
            id: id, date: dateInt(2026, 3, day), name: "Breakfast",
            loggedAt: at(2026, 3, day, 7, 30), sourceEventId: "ev-\(id)",
            items: [
                Fixture.mealItem(id: "\(id)-1", mealId: id, foodId: "oats", amount: 0.8, kcal: 300),
                MealItem(id: "\(id)-q", mealId: id, foodId: MealItem.quickAddFoodId, amount: 1,
                         kcal: 120, protein: 0, carbs: 30, fat: 0, quickName: "Coffee"),
            ])
    }

    @Test("a meal copied to another day keeps its time of day, gets new ids and no event link")
    func copyToOtherDay() throws {
        let store = try StoreHarness(now: at(2026, 3, 10, 9)).meals
        let copy = store.copy(breakfast(), to: dateInt(2026, 3, 12))
        #expect(copy.id != "b")
        #expect(copy.date == 20260312)
        #expect(copy.loggedAt == at(2026, 3, 12, 7, 30))
        #expect(copy.sourceEventId == nil)
        #expect(copy.items.map(\.mealId) == [copy.id, copy.id])
        #expect(Set(copy.items.map(\.id)).isDisjoint(with: ["b-1", "b-q"]))
        #expect(copy.items[1].isQuickAdd)
        #expect(copy.items[1].quickName == "Coffee")
        #expect(copy.totalKcal == 420)
    }

    @Test("a meal copied to today is logged now")
    func copyToTodayIsNow() throws {
        let store = try StoreHarness(now: at(2026, 3, 10, 9)).meals
        let copy = store.copy(breakfast(), to: dateInt(2026, 3, 10))
        #expect(copy.loggedAt == at(2026, 3, 10, 9))
    }

    @Test("copyMeal saves the copy; editing the copy leaves the original alone")
    func copyMealIsIndependent() async throws {
        let store = try StoreHarness(now: at(2026, 3, 10, 9)).meals
        try await store.addMeal(breakfast())
        var copy = try await store.copyMeal(breakfast(), to: dateInt(2026, 3, 10))
        #expect(store.todayMeals.map(\.id) == [copy.id])
        copy.items[0].kcal = 999
        try await store.updateMeal(copy)
        let original = await store.meal(byId: "b")
        #expect(original?.items.first { $0.id == "b-1" }?.kcal == 300)
    }

    @Test("copyDay copies every logged meal of the day with items, quick adds included")
    func copyDayCopiesLoggedMeals() async throws {
        let store = try StoreHarness(now: at(2026, 3, 10, 9)).meals
        try await store.addMeal(breakfast(id: "b"))
        try await store.addMeal(breakfast(id: "l"))
        try await store.addMeal(Fixture.meal(id: "empty", date: dateInt(2026, 3, 8), name: "Empty"))
        try await store.addMeal(breakfast(id: "other", day: 7))
        let count = try await store.copyDay(from: dateInt(2026, 3, 8), to: dateInt(2026, 3, 10))
        #expect(count == 2)
        #expect(store.todayMeals.count == 2)
        #expect(store.todayMeals.allSatisfy { $0.sourceEventId == nil && $0.items.count == 2 })
        #expect(store.totalKcal == 840)
        // The source day is untouched.
        #expect(try await store.copyableMeals(on: dateInt(2026, 3, 8)).map(\.id).sorted() == ["b", "l"])
    }

    @Test("the previous day's copyable meals are counted from the selected day, across a month edge")
    func previousDayCount() async throws {
        let store = try StoreHarness(now: at(2026, 3, 1, 9)).meals
        #expect(MealFeatureStore.dayBefore(20260301) == 20260228)
        #expect(await store.previousDayCopyableCount() == 0)
        try await store.addMeal(breakfast(id: "x", day: 1).with(date: 20260228))
        try await store.addMeal(Fixture.meal(id: "empty", date: 20260228))
        #expect(await store.previousDayCopyableCount() == 1)
        try await store.copyDay(from: MealFeatureStore.dayBefore(store.selectedDate), to: store.selectedDate)
        #expect(store.todayMeals.count == 1)
    }

    @Test("copying a day onto itself copies nothing")
    func copyDayOntoItself() async throws {
        let store = try StoreHarness(now: at(2026, 3, 10, 9)).meals
        try await store.addMeal(breakfast(day: 10))
        #expect(try await store.copyDay(from: dateInt(2026, 3, 10), to: dateInt(2026, 3, 10)) == 0)
        #expect(store.todayMeals.count == 1)
    }

    @Test("copyDay through SwiftData keeps item ids unique")
    func copyDayTwiceMakesTwoSets() async throws {
        let store = try StoreHarness(now: at(2026, 3, 10, 9)).meals
        try await store.addMeal(breakfast())
        try await store.copyDay(from: dateInt(2026, 3, 8), to: dateInt(2026, 3, 10))
        try await store.copyDay(from: dateInt(2026, 3, 8), to: dateInt(2026, 3, 10))
        let ids = store.todayMeals.flatMap { $0.items.map(\.id) }
        #expect(ids.count == 4)
        #expect(Set(ids).count == 4)
    }
}

// MARK: - Barcode lookup order (Q3)

@Suite("Meals — barcode lookup order")
@MainActor
struct BarcodeLookupTests {
    private let hummus = OnlineFoodProduct(
        barcode: "7290000066318", name: "חומוס", brand: "צבר",
        kcalPer100g: 281, proteinPer100g: 7.2, carbsPer100g: 11, fatPer100g: 23.5)

    @Test("an own food with the barcode wins and nothing goes online")
    func ownFoodFirst() async throws {
        let h = try StoreHarness()
        h.onlineProducts.products[hummus.barcode] = hummus
        var own = Fixture.food(id: "mine", name: "My hummus")
        own.barcode = "7290000066318"
        try await h.meals.insertFood(own)
        let result = await h.meals.lookUpBarcode(" 7290000066318\n")
        #expect(result == .foundLocally(own))
        #expect(h.onlineProducts.lookups.isEmpty)
    }

    @Test("unknown here, known online: an unsaved prefilled per-100 g food with the barcode")
    func foundOnline() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 9))
        h.onlineProducts.products[hummus.barcode] = hummus
        let result = await h.meals.lookUpBarcode("7290000066318")
        guard case .foundOnline(let food) = result else {
            Issue.record("expected foundOnline, got \(result)")
            return
        }
        #expect(food.name == "חומוס")
        #expect(food.brand == "צבר")
        #expect(food.barcode == "7290000066318")
        #expect(food.kcalPerUnit == 281)
        #expect(food.unit == FoodServingUnit.per100g.rawValue)
        #expect(food.createdAt == at(2026, 3, 10, 9))
        await h.meals.loadFoods()
        #expect(h.meals.foods.isEmpty)   // not saved until the user reviews it
        #expect(h.onlineProducts.lookups == ["7290000066318"])
    }

    @Test("saved once, the next scan is found locally")
    func savedThenLocal() async throws {
        let h = try StoreHarness()
        h.onlineProducts.products[hummus.barcode] = hummus
        guard case .foundOnline(let food) = await h.meals.lookUpBarcode("7290000066318") else {
            Issue.record("expected foundOnline")
            return
        }
        try await h.meals.insertFood(food)
        #expect(await h.meals.lookUpBarcode("7290000066318") == .foundLocally(food))
        #expect(h.onlineProducts.lookups.count == 1)
    }

    @Test("unknown everywhere is not found; no connection is offline")
    func notFoundAndOffline() async throws {
        let h = try StoreHarness()
        #expect(await h.meals.lookUpBarcode("12345670") == .notFound(barcode: "12345670"))
        h.onlineProducts.offline = true
        #expect(await h.meals.lookUpBarcode("12345670") == .offline(barcode: "12345670"))
    }

    @Test("something that isn't a barcode never goes online")
    func invalidNeverOnline() async throws {
        let h = try StoreHarness()
        #expect(await h.meals.lookUpBarcode("abc") == .notFound(barcode: "abc"))
        #expect(h.onlineProducts.lookups.isEmpty)
    }

    @Test("a store without an online lookup answers not found")
    func noOnlineLookup() async throws {
        let h = try StoreHarness()
        let store = h.flakyMeals()
        #expect(await store.lookUpBarcode("12345670") == .notFound(barcode: "12345670"))
    }

    @Test("a failing local lookup is reported and still asks online")
    func localFailureStillOnline() async throws {
        let h = try StoreHarness()
        let store = MealFeatureStore(
            store: h.flaky, foodStore: h.flaky, templateStore: h.flaky,
            onlineLookup: h.onlineProducts, now: h.clock.read)
        h.onlineProducts.products[hummus.barcode] = hummus
        h.flaky.failing = true
        guard case .foundOnline = await store.lookUpBarcode("7290000066318") else {
            Issue.record("expected foundOnline")
            return
        }
        #expect(store.didFail)
    }
}

private extension Meal {
    func with(date: Int) -> Meal { var m = self; m.date = date; return m }
}

// MARK: - Recipes (L11)

@Suite("Meals — recipes (L11)")
struct RecipeStoreTests {
    @MainActor private func seeded() async throws -> (StoreHarness, MealFeatureStore) {
        let h = try StoreHarness()
        let store = h.meals
        try await store.insertFood(Fixture.food(id: "egg", name: "Eggs", unit: "100g", kcal: 143, protein: 12.6, carbs: 0.7, fat: 9.5))
        try await store.insertFood(Fixture.food(id: "tom", name: "Tomatoes", unit: "100g", kcal: 18, protein: 0.9, carbs: 3.9, fat: 0.2))
        return (h, store)
    }

    private func shakshuka(id: String = "recipe-s", cooked: Double? = nil) -> Recipe {
        Recipe(id: id, name: "Shakshuka", components: [
            RecipeComponent(id: "c1", foodId: "egg", amount: 3),
            RecipeComponent(id: "c2", foodId: "tom", amount: 4),
        ], servings: 3, cookedGrams: cooked, createdAt: referenceNow, updatedAt: referenceNow)
    }

    @Test("a saved recipe is a food in search, not a meal template")
    @MainActor func savedRecipeIsAFood() async throws {
        let (_, store) = try await seeded()
        try await store.saveRecipe(shakshuka())
        #expect(store.recipes.map(\.id) == ["recipe-s"])
        #expect(store.mealTemplates.isEmpty)
        let food = try #require(store.food(byId: "recipe-s"))
        #expect(food.servingKind == .perCount)
        #expect(abs(food.kcalPerUnit - (429 + 72) / 3) < 1e-9)

        // Reloading from the database gives the same recipe back.
        await store.loadTemplates()
        #expect(store.recipe(byId: "recipe-s")?.components.count == 2)
        #expect(store.recipe(byId: "recipe-s")?.servings == 3)
    }

    @Test("editing a recipe updates its food but not meals already logged")
    @MainActor func editKeepsLoggedMeals() async throws {
        let (_, store) = try await seeded()
        try await store.saveRecipe(shakshuka())
        let food = try #require(store.food(byId: "recipe-s"))
        let m = FoodNutritionMath.computeMacros(food, storedQuantity: 1)
        let meal = Fixture.meal(id: "m1", date: store.selectedDate, name: "Dinner", items: [
            MealItem(id: "i1", mealId: "m1", foodId: food.id, amount: 1,
                     kcal: m.kcal, protein: m.protein, carbs: m.carbs, fat: m.fat)])
        try await store.addMeal(meal)

        var edited = try #require(store.recipe(byId: "recipe-s"))
        edited.servings = 6
        edited.cookedGrams = 900
        try await store.saveRecipe(edited)

        #expect(store.food(byId: "recipe-s")?.servingKind == .per100g)
        #expect(store.recipe(byId: "recipe-s")?.cookedGrams == 900)
        let logged = try #require(store.todayMeals.first?.items.first)
        #expect(abs(logged.kcal - m.kcal) < 1e-9)
        // The logged "1 serving" is restated in the new unit: one 150 g serving.
        #expect(abs(logged.amount - 1.5) < 1e-9)
    }

    @Test("removing the cooked weight drops its row")
    @MainActor func clearWeight() async throws {
        let (_, store) = try await seeded()
        try await store.saveRecipe(shakshuka(cooked: 700))
        var r = try #require(store.recipe(byId: "recipe-s"))
        r.cookedGrams = nil
        try await store.saveRecipe(r)
        await store.loadTemplates()
        #expect(store.recipe(byId: "recipe-s")?.cookedGrams == nil)
        #expect(store.food(byId: "recipe-s")?.servingKind == .perCount)
    }

    @Test("duplicate makes an independent copy; delete removes recipe and food")
    @MainActor func duplicateAndDelete() async throws {
        let (_, store) = try await seeded()
        try await store.saveRecipe(shakshuka())
        let copy = try await store.duplicateRecipe(try #require(store.recipe(byId: "recipe-s")), name: "Shakshuka 2")
        #expect(store.recipes.count == 2)
        #expect(Recipe.isRecipeId(copy.id))
        #expect(store.food(byId: copy.id)?.name == "Shakshuka 2")

        try await store.deleteRecipe(id: "recipe-s")
        #expect(store.recipes.map(\.id) == [copy.id])
        #expect(store.food(byId: "recipe-s") == nil)
        await store.loadTemplates()
        #expect(store.recipes.map(\.id) == [copy.id])
    }
}

@Suite("Meals — personal food ranking")
@MainActor
struct MealPersonalRankingTests {
    @Test("opening the picker loads the user's habits: recent list by decayed use, search boosted among equals")
    func personalSearch() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 12))
        let store = h.meals
        for (id, name) in [("plain", "Yogurt"), ("greek", "Yogurt greek"), ("bio", "Yogurt bio"), ("hum", "חומוס")] {
            try await store.insertFood(Fixture.food(id: id, name: name))
        }
        func log(_ id: String, _ day: Int, _ food: String) async throws {
            try await store.addMeal(Fixture.meal(id: id, date: dateInt(2026, 3, day), loggedAt: at(2026, 3, day, 12),
                                                 items: [Fixture.mealItem(id: "\(id)-0", mealId: id, foodId: food)]))
        }
        try await log("a", 10, "bio")
        try await log("b", 9, "hum")
        try await log("c", 8, "hum")
        #expect(store.searchFoods("yogurt").map(\.id) == ["plain", "bio", "greek"])   // before loading habits
        let recent = await store.recentFoods()
        #expect(recent.map(\.foodId) == ["hum", "bio"])
        #expect(recent.first?.count == 2)
        #expect(store.searchFoods("yogurt").map(\.id) == ["plain", "bio", "greek"])   // exact still first
        #expect(store.searchFoods("yogurt ").map(\.id) == ["plain", "bio", "greek"])
        #expect(store.searchFoods("yog").map(\.id) == ["bio", "plain", "greek"])      // all prefixes: logged first
        #expect(store.searchFoods("").map(\.id).prefix(2) == ["hum", "bio"])
    }
}

@Suite("Meals — quick multi-add and its undo")
@MainActor
struct MealMultiAddTests {
    private func item(_ id: String, _ food: String, kcal: Double = 100) -> MealItem {
        Fixture.mealItem(id: id, mealId: "unset", foodId: food, kcal: kcal)
    }

    private func harnessWithMeal(_ h: StoreHarness, _ store: MealFeatureStore) async throws {
        try await store.addMeal(Fixture.meal(id: "m1", date: store.selectedDate, loggedAt: h.clock.now,
                                             items: [Fixture.mealItem(id: "old", mealId: "m1", foodId: "bread")]))
    }

    @Test("every picked item is saved into the meal in one step, the meal's own items kept")
    func addsAll() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 13))
        let store = h.meals
        try await harnessWithMeal(h, store)
        let added = try await store.addItems([item("a", "rice"), item("b", "egg"), item("c", "milk")], toMealId: "m1")
        #expect(added.mealId == "m1")
        #expect(added.itemIds == ["a", "b", "c"])
        let meal = try #require(await store.meal(byId: "m1"))
        #expect(Set(meal.items.map(\.id)) == ["old", "a", "b", "c"])
        #expect(meal.items.allSatisfy { $0.mealId == "m1" })     // mealId set by the store
        #expect(store.todayMeals.first?.items.count == 4)        // reloaded
    }

    @Test("undo takes back exactly that step; items added since stay; twice changes nothing")
    func undoExactly() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 13))
        let store = h.meals
        try await harnessWithMeal(h, store)
        let added = try await store.addItems([item("a", "rice"), item("b", "egg")], toMealId: "m1")
        h.clock.advance(by: 60)
        try await store.addItems([item("later", "apple")], toMealId: "m1")
        try await store.undoAdd(added)
        #expect(Set(try #require(await store.meal(byId: "m1")).items.map(\.id)) == ["old", "later"])
        try await store.undoAdd(added)
        #expect(Set(try #require(await store.meal(byId: "m1")).items.map(\.id)) == ["old", "later"])
        #expect(store.todayMeals.first?.items.count == 2)
    }

    @Test("undo after the user deleted one of the items removes only the rest")
    func undoAfterPartialDelete() async throws {
        let h = try StoreHarness()
        let store = h.meals
        try await harnessWithMeal(h, store)
        let added = try await store.addItems([item("a", "rice"), item("b", "egg")], toMealId: "m1")
        try await store.deleteMealItem(id: "a")
        try await store.undoAdd(added)
        #expect(try #require(await store.meal(byId: "m1")).items.map(\.id) == ["old"])
    }

    @Test("nothing picked adds nothing; an unknown meal throws and saves nothing")
    func emptyAndMissing() async throws {
        let h = try StoreHarness()
        let store = h.meals
        try await harnessWithMeal(h, store)
        let none = try await store.addItems([], toMealId: "m1")
        #expect(none.count == 0)
        await #expect(throws: MealItemsError.mealNotFound) {
            try await store.addItems([item("x", "rice")], toMealId: "gone")
        }
        #expect(try await h.data.mealItems(byMealId: "gone").isEmpty)
        try await store.undoAdd(none)                             // harmless
    }

    @Test("a failure part-way removes the items already saved and rethrows: all or nothing")
    func rollsBack() async throws {
        let h = try StoreHarness()
        let store = h.flakyMeals()
        try await harnessWithMeal(h, store)
        h.flaky.failMealItemInsertsAfter = 2                      // a, b saved; c fails
        await #expect(throws: InjectedFailure.self) {
            try await store.addItems([item("a", "rice"), item("b", "egg"), item("c", "milk")], toMealId: "m1")
        }
        h.flaky.failMealItemInsertsAfter = nil
        #expect(try await h.data.mealItems(byMealId: "m1").map(\.id) == ["old"])
        #expect(store.todayMeals.first?.items.map(\.id) == ["old"])
    }

    @Test("the starting portion is the last one logged, from the habits loaded with the injected clock")
    func lastPortionFromHabits() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 13))
        let store = h.meals
        let rice = Fixture.food(id: "rice", name: "אורז", unit: "100g")
        try await store.insertFood(rice)
        try await store.addMeal(Fixture.meal(id: "y", date: dateInt(2026, 3, 9), loggedAt: at(2026, 3, 9, 13),
                                             items: [Fixture.mealItem(id: "y1", mealId: "y", foodId: "rice", amount: 1.2)]))
        try await store.addMeal(Fixture.meal(id: "z", date: dateInt(2026, 3, 10), loggedAt: at(2026, 3, 10, 8),
                                             items: [Fixture.mealItem(id: "z1", mealId: "z", foodId: "rice", amount: 1.8)]))
        _ = await store.recentFoods()
        let last = store.foodUsage.lastAmounts["rice"]
        #expect(last == 1.8)
        #expect(FoodMultiPick.startingAmount(for: rice, lastStored: last, fallback: 100) == 180)
    }
}

@Suite("Meals — repeat a past meal")
@MainActor
struct MealRepeatTests {
    private func meal(_ id: String, _ y: Int, _ m: Int, _ d: Int, _ hour: Int, items: [String]) -> Meal {
        Fixture.meal(id: id, date: dateInt(y, m, d), name: id, loggedAt: at(y, m, d, hour),
                     items: items.map { Fixture.mealItem(id: "\(id)-\($0)", mealId: id, foodId: $0) })
    }

    @Test("the last 7 days, today included; 8 days ago is out; the meal being filled is left out and its slot is first")
    func window() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 20))
        let store = h.meals
        try await store.addMeal(meal("old", 2026, 3, 3, 19, items: ["rice"]))       // 8th day back
        try await store.addMeal(meal("first", 2026, 3, 4, 8, items: ["oats"]))      // 7th day back
        try await store.addMeal(meal("lunch", 2026, 3, 9, 12, items: ["rice", "egg"]))
        try await store.addMeal(meal("dinnerY", 2026, 3, 9, 19, items: ["salad"]))
        try await store.addMeal(meal("target", 2026, 3, 10, 19, items: ["bread"]))
        let groups = await store.pastMeals(for: "target")
        #expect(groups.map(\.slot) == [.dinner, .breakfast, .lunch])
        #expect(groups.flatMap(\.meals).map(\.id).sorted() == ["dinnerY", "first", "lunch"])
    }

    @Test("a new meal (not saved yet) puts the slot of the hour now first")
    func newMealSlot() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 12))
        let store = h.meals
        try await store.addMeal(meal("b", 2026, 3, 9, 8, items: ["oats"]))
        try await store.addMeal(meal("l", 2026, 3, 9, 12, items: ["rice"]))
        #expect(await store.pastMeals(for: nil).map(\.slot) == [.lunch, .breakfast])
        h.clock.advance(by: 86_400 * 7)                                       // a week later: gone
        #expect(await store.pastMeals(for: nil).isEmpty)
    }

    @Test("repeat copies every item with new ids into the meal; the source is untouched; one undo takes it back")
    func repeatAndUndo() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 13))
        let store = h.meals
        let source = meal("y", 2026, 3, 9, 13, items: ["rice", "egg"])
        try await store.addMeal(source)
        try await store.addMeal(meal("t", 2026, 3, 10, 13, items: ["bread"]))
        let added = try await store.repeatMeal(source, into: "t")
        #expect(added.count == 2)
        let target = try #require(await store.meal(byId: "t"))
        #expect(target.items.count == 3)
        let copies = target.items.filter { added.itemIds.contains($0.id) }
        #expect(Set(copies.map(\.foodId)) == ["rice", "egg"])
        #expect(copies.allSatisfy { $0.mealId == "t" && !$0.id.hasPrefix("y-") })
        #expect(copies.map(\.kcal).reduce(0, +) == source.items.map(\.kcal).reduce(0, +))
        #expect(try #require(await store.meal(byId: "y")).items.map(\.id).sorted() == ["y-egg", "y-rice"])
        try await store.undoAdd(added)
        #expect(try #require(await store.meal(byId: "t")).items.map(\.foodId) == ["bread"])
    }

    @Test("quick-add items keep their name when repeated")
    func keepsQuickName() {
        var item = Fixture.mealItem(id: "q", mealId: "y")
        item.quickName = "קפה"
        let copy = MealFeatureStore.copiedItem(item, into: "t")
        #expect(copy.quickName == "קפה" && copy.mealId == "t" && copy.id != "q")
    }

    @Test("repeating into a meal that is gone throws and saves nothing")
    func missingTarget() async throws {
        let h = try StoreHarness()
        let store = h.meals
        let source = meal("y", 2026, 3, 9, 13, items: ["rice"])
        try await store.addMeal(source)
        await #expect(throws: MealItemsError.mealNotFound) {
            try await store.repeatMeal(source, into: "gone")
        }
        #expect(try await h.data.mealItems(byMealId: "gone").isEmpty)
    }

    @Test("a failure part-way saves nothing")
    func rollsBack() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 13))
        let store = h.flakyMeals()
        let source = meal("y", 2026, 3, 9, 13, items: ["rice", "egg", "milk"])
        try await store.addMeal(source)
        try await store.addMeal(meal("t", 2026, 3, 10, 13, items: ["bread"]))
        h.flaky.failMealItemInsertsAfter = 1
        await #expect(throws: InjectedFailure.self) { try await store.repeatMeal(source, into: "t") }
        h.flaky.failMealItemInsertsAfter = nil
        #expect(try await h.data.mealItems(byMealId: "t").map(\.id) == ["t-bread"])
    }
}

@Suite("Meals — editing and deleting a custom food")
@MainActor
struct CustomFoodSafetyTests {
    private let snack = Fixture.food(id: "mine", name: "חטיף ביתי", unit: "100g", kcal: 400, protein: 10, carbs: 50, fat: 18)

    private func logged(_ h: StoreHarness, _ store: MealFeatureStore) async throws {
        try await store.insertFood(snack)
        let item = Fixture.mealItem(id: "i1", mealId: "m1", foodId: "mine", amount: 0.5, kcal: 200, protein: 5, carbs: 25, fat: 9)
        try await store.addMeal(Fixture.meal(id: "m1", date: store.selectedDate, loggedAt: h.clock.now, items: [item]))
    }

    @Test("editing the food never changes meals already logged")
    func editKeepsLogged() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 13))
        let store = h.meals
        try await logged(h, store)
        var edited = snack
        edited.kcalPerUnit = 900
        edited.name = "חטיף אחר"
        h.clock.advance(by: 60)
        try await store.updateFood(edited)
        let item = try #require(await store.meal(byId: "m1")?.items.first)
        #expect(item.kcal == 200 && item.protein == 5 && item.carbs == 25 && item.fat == 9 && item.amount == 0.5)
        #expect(store.food(byId: "mine")?.kcalPerUnit == 900)
    }

    @Test("delete: logged items keep their values and get the food's name; the food leaves search")
    func deleteKeepsLogged() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 13))
        let store = h.meals
        try await logged(h, store)
        #expect(try await store.use(ofFood: "mine") == FoodUse(loggedItems: 1, templates: 0))
        let deletion = try await store.deleteCustomFood(id: "mine")
        #expect(deletion.namedItemIds == ["i1"])
        let item = try #require(await store.meal(byId: "m1")?.items.first)
        #expect(item.kcal == 200 && item.protein == 5 && item.amount == 0.5 && item.foodId == "mine")
        #expect(item.quickName == "חטיף ביתי" && !item.isQuickAdd)
        #expect(store.food(byId: "mine") == nil)
        #expect(store.searchFoods("חטיף ביתי").allSatisfy { $0.id != "mine" })
        #expect(store.todayMeals.first?.totalKcal == 200)
    }

    @Test("undo brings the food back; the logged meal is unchanged")
    func undoDelete() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 13))
        let store = h.meals
        try await logged(h, store)
        let deletion = try await store.deleteCustomFood(id: "mine")
        try await store.undoDeleteFood(deletion)
        #expect(store.food(byId: "mine")?.name == "חטיף ביתי")
        #expect(try #require(await store.meal(byId: "m1")?.items.first).kcal == 200)
    }

    @Test("a quick add's own name is never overwritten")
    func quickAddUntouched() async throws {
        let h = try StoreHarness()
        let store = h.meals
        try await store.insertFood(snack)
        var mine = Fixture.mealItem(id: "i1", mealId: "m1", foodId: "mine")
        mine.quickName = "שם שכבר נכתב"
        try await store.addMeal(Fixture.meal(id: "m1", date: store.selectedDate, items: [mine]))
        let deletion = try await store.deleteCustomFood(id: "mine")
        #expect(deletion.namedItemIds.isEmpty)
        #expect(try #require(await store.meal(byId: "m1")?.items.first).quickName == "שם שכבר נכתב")
    }

    @Test("a catalog food, a missing food and a food a template uses are not deleted")
    func refused() async throws {
        let h = try StoreHarness()
        let store = h.meals
        var catalog = Fixture.food(id: "cat", name: "אורז")
        catalog.isStarter = true
        try await store.insertFood(catalog)
        try await store.insertFood(snack)
        try await store.insertMealTemplate(Fixture.mealTemplate(
            id: "t1", items: [Fixture.mealTemplateItem(id: "ti", templateId: "t1", foodId: "mine")]))
        await #expect(throws: FoodDeleteError.catalogFood) { try await store.deleteCustomFood(id: "cat") }
        await #expect(throws: FoodDeleteError.notFound) { try await store.deleteCustomFood(id: "nope") }
        await #expect(throws: FoodDeleteError.usedInTemplates(1)) { try await store.deleteCustomFood(id: "mine") }
        #expect(try await store.use(ofFood: "mine") == FoodUse(loggedItems: 0, templates: 1))
        #expect(store.food(byId: "mine") != nil && store.food(byId: "cat") != nil)
    }

    @Test("similar foods come from the loaded foods, the food being edited left out")
    func similar() async throws {
        let h = try StoreHarness()
        let store = h.meals
        try await store.insertFood(snack)
        #expect(store.similarFoods(toName: "חטיף ביתי", brand: nil).map(\.id).contains("mine"))
        #expect(store.similarFoods(toName: "חטיףביתי", brand: nil).map(\.id).contains("mine"))
        #expect(!store.similarFoods(toName: "חטיף ביתי", brand: nil, excluding: "mine").map(\.id).contains("mine"))
    }
}

@Suite("Meals — logging speed defaults")
@MainActor
struct MealLoggingSpeedTests {
    @Test("the new meal's slot comes from the store's injected clock")
    func slotFromClock() throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 8))
        #expect(h.meals.newMealSlot == .breakfast)
        #expect(h.meals.currentDate == at(2026, 3, 10, 8))
        h.clock.advance(by: 11 * 3600)                       // 19:00
        #expect(h.meals.newMealSlot == .dinner)
    }

    @Test("a food logged before starts at that portion whichever way it is picked")
    func lastPortionEverywhere() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 13))
        let store = h.meals
        let rice = Fixture.food(id: "rice", name: "אורז", unit: "100g")
        try await store.insertFood(rice)
        try await store.addMeal(Fixture.meal(id: "y", date: dateInt(2026, 3, 9), loggedAt: at(2026, 3, 9, 13),
                                             items: [Fixture.mealItem(id: "y1", mealId: "y", foodId: "rice", amount: 1.2)]))
        _ = await store.recentFoods()
        #expect(MealLoggingDefaults.startingAmount(for: rice, usage: store.foodUsage, fallback: 100) == 120)
        let egg = Fixture.food(id: "egg", name: "ביצה", unit: "piece")
        #expect(MealLoggingDefaults.startingAmount(for: egg, usage: store.foodUsage) == 1)   // never logged
    }

    @Test("one tap logs a favourite now with today's numbers; deleting it is the undo")
    func logFavorite() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 13))
        let store = h.meals
        try await store.insertFood(Fixture.food(id: "oats", name: "שיבולת שועל", unit: "100g", kcal: 389))
        let template = Fixture.mealTemplate(
            id: "fav", name: "בוקר קבוע", isFavorite: true,
            items: [Fixture.mealTemplateItem(id: "ti", templateId: "fav", foodId: "oats", amount: 0.8)])
        try await store.insertMealTemplate(template)
        let meal = try await store.logTemplate(template)
        #expect(meal.date == dateInt(2026, 3, 10) && meal.loggedAt == at(2026, 3, 10, 13))
        #expect(meal.name == "בוקר קבוע" && meal.items.count == 1)
        #expect(abs((meal.items.first?.kcal ?? 0) - 311.2) < 0.001)
        #expect(store.todayMeals.map(\.id) == [meal.id])
        try await store.deleteMeal(id: meal.id)
        #expect(store.todayMeals.isEmpty)
    }
}
