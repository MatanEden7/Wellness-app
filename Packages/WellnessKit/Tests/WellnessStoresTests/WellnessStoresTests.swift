import Testing
import Foundation
@testable import WellnessStores
@testable import WellnessModels
@testable import WellnessPersistence

// MARK: - Meals

@Suite("Meals — MealFeatureStore")
struct MealStoreTests {

    @MainActor
    private func makeStore() -> MealFeatureStore {
        MealFeatureStore(
            store: InMemoryMealStore(),
            foodStore: InMemoryFoodStore(),
            templateStore: InMemoryMealTemplateStore()
        )
    }

    @Test("dateInt round-trips today")
    @MainActor func dateIntRoundTrip() {
        let now = Date()
        let intVal = MealFeatureStore.dateInt(from: now)
        let back = MealFeatureStore.date(from: intVal)
        let cal = Calendar.current
        #expect(cal.isDate(back, inSameDayAs: now))
    }

    @Test("load returns meals for selectedDate")
    @MainActor func loadMealsForToday() async throws {
        let store = makeStore()
        let today = store.selectedDate
        let meal = Meal(id: "m1", date: today, name: "Breakfast")
        try await store.addMeal(meal)
        #expect(store.todayMeals.count == 1)
        #expect(store.todayMeals.first?.name == "Breakfast")
    }

    @Test("meals on different date not in todayMeals")
    @MainActor func mealsFilteredByDate() async throws {
        let store = makeStore()
        let meal = Meal(id: "m1", date: 20200101, name: "Old Meal")
        try await store.addMeal(meal)
        #expect(store.todayMeals.isEmpty)
    }

    @Test("selectDate switches loaded meals")
    @MainActor func selectDateSwitches() async throws {
        let store = makeStore()
        let meal = Meal(id: "m1", date: 20260101, name: "Jan Meal")
        try await store.addMeal(meal)
        #expect(store.todayMeals.isEmpty)
        await store.selectDate(20260101)
        #expect(store.todayMeals.count == 1)
    }

    @Test("deleteMeal removes from todayMeals")
    @MainActor func deleteMeal() async throws {
        let store = makeStore()
        let today = store.selectedDate
        let meal = Meal(id: "m1", date: today, name: "Lunch")
        try await store.addMeal(meal)
        #expect(store.todayMeals.count == 1)
        try await store.deleteMeal(id: "m1")
        #expect(store.todayMeals.isEmpty)
    }

    @Test("nutrition totals computed from todayMeals")
    @MainActor func nutritionTotals() async throws {
        let store = makeStore()
        let today = store.selectedDate
        let items = [
            MealItem(id: "i1", mealId: "m1", foodId: "f1", amount: 1,
                     kcal: 200, protein: 20, carbs: 30, fat: 5),
            MealItem(id: "i2", mealId: "m1", foodId: "f2", amount: 1,
                     kcal: 100, protein: 10, carbs: 15, fat: 3)
        ]
        let meal = Meal(id: "m1", date: today, name: "Lunch", items: items)
        try await store.addMeal(meal)
        #expect(store.totalKcal == 300)
        #expect(store.totalProtein == 30)
        #expect(store.totalCarbs == 45)
        #expect(store.totalFat == 8)
    }

    @Test("toggleFavorite flips isFavorite on template")
    @MainActor func toggleFavorite() async throws {
        let store = makeStore()
        let template = MealTemplate(id: "t1", name: "Fav", isFavorite: false)
        try await store.insertMealTemplate(template)
        await store.loadTemplates()
        #expect(store.favoriteMealTemplates.isEmpty)
        try await store.toggleFavorite(id: "t1")
        #expect(store.favoriteMealTemplates.count == 1)
        try await store.toggleFavorite(id: "t1")
        #expect(store.favoriteMealTemplates.isEmpty)
    }

    @Test("foods CRUD through feature store")
    @MainActor func foodsCRUD() async throws {
        let store = makeStore()
        let food = FoodItem(
            id: "f1", name: "Rice", unit: "100g",
            kcalPerUnit: 130, proteinPerUnit: 3, carbsPerUnit: 28, fatPerUnit: 0.5
        )
        try await store.insertFood(food)
        await store.loadFoods()
        #expect(store.food(byId: "f1")?.name == "Rice")
        try await store.deleteFood(id: "f1")
        #expect(store.food(byId: "f1") == nil)
    }
}

// MARK: - Workouts

@Suite("Workouts — WorkoutFeatureStore")
struct WorkoutStoreTests {

    @MainActor
    private func makeStore() -> WorkoutFeatureStore {
        WorkoutFeatureStore(
            templateStore: InMemoryWorkoutTemplateStore(),
            sessionStore: InMemoryWorkoutSessionStore(),
            exerciseStore: InMemoryExerciseStore()
        )
    }

    @Test("load populates templates and sessions")
    @MainActor func loadPopulates() async throws {
        let store = makeStore()
        await store.load()
        #expect(store.templates.isEmpty)
        #expect(store.recentSessions.isEmpty)
    }

    @Test("startSession creates active session")
    @MainActor func startSession() async throws {
        let store = makeStore()
        let session = try await store.startSession(templateId: nil)
        #expect(store.activeSession?.id == session.id)
        #expect(store.recentSessions.count == 1)
    }

    @Test("endSession clears active and sets endedAt")
    @MainActor func endSession() async throws {
        let store = makeStore()
        let session = try await store.startSession(templateId: nil)
        try await store.endSession(session.id)
        #expect(store.activeSession == nil)
        let ended = await store.session(byId: session.id)
        #expect(ended?.endedAt != nil)
    }

    @Test("deleteSession removes from recentSessions")
    @MainActor func deleteSession() async throws {
        let store = makeStore()
        let session = try await store.startSession(templateId: nil)
        try await store.deleteSession(id: session.id)
        #expect(store.recentSessions.isEmpty)
        #expect(store.activeSession == nil)
    }

    @Test("template CRUD and favorites")
    @MainActor func templateCRUD() async throws {
        let store = makeStore()
        let template = WorkoutTemplate(id: "t1", name: "Push Day", isFavorite: false)
        try await store.insertTemplate(template)
        #expect(store.templates.count == 1)
        #expect(store.favoriteTemplates.isEmpty)
        try await store.toggleFavorite(id: "t1")
        #expect(store.favoriteTemplates.count == 1)
        try await store.deleteTemplate(id: "t1")
        #expect(store.templates.isEmpty)
    }

    @Test("exercise CRUD through feature store")
    @MainActor func exerciseCRUD() async throws {
        let store = makeStore()
        let ex = Exercise(id: "e1", name: "Squat", primaryMuscle: "quads")
        try await store.insertExercise(ex)
        #expect(store.exercise(byId: "e1")?.name == "Squat")
        try await store.deleteExercise(id: "e1")
        #expect(store.exercise(byId: "e1") == nil)
    }
}

// MARK: - Sleep

@Suite("Sleep — SleepFeatureStore")
struct SleepStoreTests {

    @MainActor
    private func makeStore() -> SleepFeatureStore {
        SleepFeatureStore(store: InMemorySleepStore())
    }

    @Test("startSleep creates active entry")
    @MainActor func startSleep() async throws {
        let store = makeStore()
        let entry = try await store.startSleep()
        #expect(store.activeSleep?.id == entry.id)
        #expect(entry.endedAt == nil)
    }

    @Test("stopSleep sets endedAt and clears active")
    @MainActor func stopSleep() async throws {
        let store = makeStore()
        let entry = try await store.startSleep()
        try await store.stopSleep(entry.id)
        #expect(store.activeSleep == nil)
        let stopped = await store.sleep(byId: entry.id)
        #expect(stopped?.endedAt != nil)
    }

    @Test("deleteSleep removes entry")
    @MainActor func deleteSleep() async throws {
        let store = makeStore()
        let entry = try await store.startSleep()
        try await store.stopSleep(entry.id)
        try await store.deleteSleep(id: entry.id)
        #expect(store.recentEntries.isEmpty)
    }

    @Test("lastNightHours returns first completed entry")
    @MainActor func lastNightHours() async throws {
        let store = makeStore()
        let entry = SleepEntry(
            id: "s1",
            startedAt: Date().addingTimeInterval(-8 * 3600),
            endedAt: Date()
        )
        try await store.insertSleep(entry)
        #expect(store.lastNightHours != nil)
        let hours = store.lastNightHours!
        #expect(hours > 7.9 && hours < 8.1)
    }

    @Test("weekAvgHours averages completed entries")
    @MainActor func weekAvgHours() async throws {
        let store = makeStore()
        for i in 0..<3 {
            let entry = SleepEntry(
                id: "s\(i)",
                startedAt: Date().addingTimeInterval(Double(-i * 86400) - 6 * 3600),
                endedAt: Date().addingTimeInterval(Double(-i * 86400))
            )
            try await store.insertSleep(entry)
        }
        let avg = store.weekAvgHours!
        #expect(avg > 5.9 && avg < 6.1)
    }
}

// MARK: - Calendar

@Suite("Calendar — CalendarFeatureStore")
struct CalendarStoreTests {

    @MainActor
    private func makeStore() -> CalendarFeatureStore {
        CalendarFeatureStore(store: InMemoryScheduledEventStore())
    }

    @Test("addEvent and load populates events")
    @MainActor func addAndLoad() async throws {
        let store = makeStore()
        let event = ScheduledEvent(id: "e1", title: "Lunch", type: .meal, scheduledAt: Date())
        try await store.addEvent(event)
        #expect(store.events.count == 1)
    }

    @Test("eventsForDate returns same-day events")
    @MainActor func eventsForSameDay() async throws {
        let store = makeStore()
        let today = Date()
        let event = ScheduledEvent(id: "e1", title: "Lunch", type: .meal, scheduledAt: today)
        try await store.addEvent(event)
        let found = store.eventsForDate(today)
        #expect(found.count == 1)
    }

    @Test("eventsForDate excludes different-day non-recurring")
    @MainActor func excludesDifferentDay() async throws {
        let store = makeStore()
        let yesterday = Date().addingTimeInterval(-86400)
        let event = ScheduledEvent(id: "e1", title: "Old", type: .meal, scheduledAt: yesterday)
        try await store.addEvent(event)
        let found = store.eventsForDate(Date())
        #expect(found.isEmpty)
    }

    @Test("eventsForDate includes daily recurring")
    @MainActor func dailyRecurrence() async throws {
        let store = makeStore()
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date())!
        let event = ScheduledEvent(
            id: "e1", title: "Daily", type: .meal,
            scheduledAt: yesterday, recurrenceType: .daily
        )
        try await store.addEvent(event)
        let found = store.eventsForDate(Date())
        #expect(found.count == 1)
    }

    @Test("eventsForDate respects recurrenceEndDate")
    @MainActor func recurrenceEndDate() async throws {
        let store = makeStore()
        let pastStart = Calendar.current.date(byAdding: .day, value: -10, to: Date())!
        let pastEnd = Calendar.current.date(byAdding: .day, value: -5, to: Date())!
        let event = ScheduledEvent(
            id: "e1", title: "Expired", type: .meal,
            scheduledAt: pastStart, recurrenceType: .daily,
            recurrenceEndDate: pastEnd
        )
        try await store.addEvent(event)
        let found = store.eventsForDate(Date())
        #expect(found.isEmpty)
    }

    @Test("eventsForDate weekly recurrence matches weekday")
    @MainActor func weeklyRecurrence() async throws {
        let store = makeStore()
        let cal = Calendar.current
        let lastWeek = cal.date(byAdding: .day, value: -7, to: Date())!
        let event = ScheduledEvent(
            id: "e1", title: "Weekly", type: .workout,
            scheduledAt: lastWeek, recurrenceType: .weekly
        )
        try await store.addEvent(event)
        let found = store.eventsForDate(Date())
        #expect(found.count == 1)
    }

    @Test("completeEvent sets status and completedAt")
    @MainActor func completeEvent() async throws {
        let store = makeStore()
        let event = ScheduledEvent(id: "e1", title: "Lunch", type: .meal, scheduledAt: Date())
        try await store.addEvent(event)
        try await store.completeEvent("e1")
        let completed = store.events.first { $0.id == "e1" }
        #expect(completed?.status == .completed)
        #expect(completed?.completedAt != nil)
    }

    @Test("deleteEvent removes from events")
    @MainActor func deleteEvent() async throws {
        let store = makeStore()
        let event = ScheduledEvent(id: "e1", title: "Lunch", type: .meal, scheduledAt: Date())
        try await store.addEvent(event)
        try await store.deleteEvent(id: "e1")
        #expect(store.events.isEmpty)
    }

    @Test("monthly recurrence matches day-of-month")
    @MainActor func monthlyRecurrence() async throws {
        let store = makeStore()
        let cal = Calendar.current
        let lastMonth = cal.date(byAdding: .month, value: -1, to: Date())!
        let event = ScheduledEvent(
            id: "e1", title: "Monthly", type: .meal,
            scheduledAt: lastMonth, recurrenceType: .monthly
        )
        try await store.addEvent(event)
        let found = store.eventsForDate(Date())
        let todayDay = cal.component(.day, from: Date())
        let eventDay = cal.component(.day, from: lastMonth)
        if todayDay == eventDay {
            #expect(found.count == 1)
        } else {
            #expect(found.isEmpty)
        }
    }
}

// MARK: - General

@Suite("General — date utilities and store init")
struct GeneralStoreTests {

    @Test("dateInt produces YYYYMMDD format")
    @MainActor func dateIntFormat() {
        var comps = DateComponents()
        comps.year = 2026; comps.month = 8; comps.day = 28
        let date = Calendar.current.date(from: comps)!
        let result = MealFeatureStore.dateInt(from: date)
        #expect(result == 20260828)
    }

    @Test("dateInt handles single-digit month and day")
    @MainActor func dateIntSingleDigit() {
        var comps = DateComponents()
        comps.year = 2026; comps.month = 1; comps.day = 5
        let date = Calendar.current.date(from: comps)!
        let result = MealFeatureStore.dateInt(from: date)
        #expect(result == 20260105)
    }

    @Test("date(from:) reconstructs correct date")
    @MainActor func dateFromInt() {
        let date = MealFeatureStore.date(from: 20260315)
        let cal = Calendar.current
        #expect(cal.component(.year, from: date) == 2026)
        #expect(cal.component(.month, from: date) == 3)
        #expect(cal.component(.day, from: date) == 15)
    }

    @Test("MealFeatureStore init sets selectedDate to today")
    @MainActor func mealStoreInitDate() {
        let store = MealFeatureStore(
            store: InMemoryMealStore(),
            foodStore: InMemoryFoodStore(),
            templateStore: InMemoryMealTemplateStore()
        )
        let expected = MealFeatureStore.dateInt(from: Date())
        #expect(store.selectedDate == expected)
    }
}
