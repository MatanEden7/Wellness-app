#if DEBUG
import Testing
import Foundation
import WellnessModels
import WellnessPersistence
import WellnessTestSupport
@testable import WellnessServices

/// One seeded store set, shared by the tests below because seeding costs about a second
/// (it inserts the whole food and exercise catalog) and every test only reads it.
/// `historyDays` is 14; the RNG inside the seed is fixed, so a given (language, now) always
/// produces the same data.
private struct Seeded: @unchecked Sendable {   // UserDefaults is thread-safe; tests only read it
    let stores: StoreSet
    let defaults: UserDefaults
    let now: Date

    static let historyDays = 8

    static func seed(language: AppLanguage, now: Date) async throws -> Seeded {
        let stores = try StoreBackend.swiftData.makeStores()
        let defaults = TestDefaults.make()
        try await stores.demoSeedService(prefs: Preferences(defaults: defaults))
            .seed(language: language, now: now, historyDays: historyDays)
        return Seeded(stores: stores, defaults: defaults, now: now)
    }

    /// Late evening, after every time of day the seed uses for "today".
    static let evening = at(2026, 3, 10, 23, 30)
    /// Early morning: today's seeded meals and workout are still ahead.
    static let morning = at(2026, 3, 10, 8)

    static let hebrewEvening = Task { try await seed(language: .hebrew, now: evening) }
    static let englishMorning = Task { try await seed(language: .english, now: morning) }
    static let englishMorningAgain = Task { try await seed(language: .english, now: morning) }

    var startOfRange: Date {
        let cal = Calendar.wellnessGregorian
        return cal.startOfDay(for: cal.date(byAdding: .day, value: -Self.historyDays, to: now)!)
    }
    var today: Int { LocalDate(now).intValue }
    var startOfToday: Date { Calendar.wellnessGregorian.startOfDay(for: now) }
}

private func hasHebrew(_ text: String) -> Bool {
    text.unicodeScalars.contains { (0x05D0...0x05EA).contains($0.value) }
}

/// Everything the seed dated after `now`, described, so a failure names it.
private func datedAfterNow(_ s: Seeded) async throws -> [String] {
    var late: [String] = []
    for meal in try await s.stores.meals.allMeals() {
        if meal.date > s.today { late.append("meal \(meal.name) on \(meal.date)") }
        if let logged = meal.loggedAt, logged > s.now { late.append("meal \(meal.name) logged \(logged)") }
    }
    for session in try await s.stores.sessions.allWorkoutSessions() {
        if session.startedAt > s.now { late.append("session started \(session.startedAt)") }
        if let ended = session.endedAt, ended > s.now { late.append("session ended \(ended)") }
    }
    for entry in try await s.stores.sleep.allSleepEntries() {
        if entry.startedAt > s.now || (entry.endedAt ?? .distantPast) > s.now { late.append("sleep \(entry.startedAt)") }
    }
    for entry in try await s.stores.bodyWeight.allBodyWeightEntries() where entry.recordedAt > s.now {
        late.append("weight \(entry.recordedAt)")
    }
    // Recurring plan events are anchored to the schedule generator's own clock, not the seed's.
    for event in try await s.stores.events.allScheduledEvents() where event.recurrenceType == .none {
        if event.scheduledAt > s.now || (event.completedAt ?? .distantPast) > s.now { late.append("event \(event.title) \(event.scheduledAt)") }
    }
    return late
}

@Suite("DemoSeedService")
struct DemoSeedServiceTests {

    // MARK: Profile

    @Test("a profile is saved with every target filled in")
    func profile() async throws {
        let s = try await Seeded.hebrewEvening.value
        let p = try #require(try await s.stores.profile.profile())
        #expect(p.calorieTarget > 0 && p.proteinTargetG > 0 && p.carbsTargetG > 0 && p.fatTargetG > 0)
        #expect(p.bmr > 0 && p.tdee > p.bmr)
    }

    // MARK: Referential integrity

    @Test("every meal item points at a meal's own id and at a food that exists")
    func mealItemsResolve() async throws {
        let s = try await Seeded.hebrewEvening.value
        let foodIds = Set(try await s.stores.foods.allFoods().map(\.id))
        let meals = try await s.stores.meals.allMeals()
        let items = meals.flatMap { meal in meal.items.map { (meal.id, $0) } }
        #expect(!items.isEmpty)
        for (mealId, item) in items {
            #expect(item.mealId == mealId)
            #expect(foodIds.contains(item.foodId), "meal item \(item.id) → missing food \(item.foodId)")
        }
    }

    @Test("every set entry points at its session and at an exercise that exists")
    func setEntriesResolve() async throws {
        let s = try await Seeded.hebrewEvening.value
        let exerciseIds = Set(try await s.stores.exercises.allExercises().map(\.id))
        let sessions = try await s.stores.sessions.allWorkoutSessions()
        let sets = sessions.flatMap { session in session.sets.map { (session.id, $0) } }
        #expect(!sets.isEmpty)
        for (sessionId, entry) in sets {
            #expect(entry.sessionId == sessionId)
            #expect(exerciseIds.contains(entry.exerciseId), "set \(entry.id) → missing exercise \(entry.exerciseId)")
        }
    }

    @Test("every workout session's template exists")
    func sessionTemplatesResolve() async throws {
        let s = try await Seeded.hebrewEvening.value
        let templateIds = Set(try await s.stores.workoutTemplates.allWorkoutTemplates().map(\.id))
        for session in try await s.stores.sessions.allWorkoutSessions() {
            let id = try #require(session.templateId)
            #expect(templateIds.contains(id))
        }
    }

    @Test("every template exercise points at an exercise that exists (rest rows aside)")
    func templateExercisesResolve() async throws {
        let s = try await Seeded.hebrewEvening.value
        let exerciseIds = Set(try await s.stores.exercises.allExercises().map(\.id))
        let rows = try await s.stores.workoutTemplates.allWorkoutTemplates().flatMap(\.exercises)
        #expect(!rows.isEmpty)
        for row in rows where !row.isRest {
            #expect(exerciseIds.contains(row.exerciseId), "template exercise \(row.id) → missing exercise \(row.exerciseId)")
        }
        #expect(rows.contains { $0.isRest })    // the seed adds explicit rests to the first template
    }

    @Test("every meal template item points at a food that exists")
    func mealTemplateItemsResolve() async throws {
        let s = try await Seeded.hebrewEvening.value
        let foodIds = Set(try await s.stores.foods.allFoods().map(\.id))
        let items = try await s.stores.mealTemplates.allMealTemplates().flatMap(\.items)
        #expect(!items.isEmpty)
        #expect(items.allSatisfy { foodIds.contains($0.foodId) })
    }

    @Test("a scheduled event's template, when it has one, exists and is of the matching kind")
    func eventTemplatesResolve() async throws {
        let s = try await Seeded.hebrewEvening.value
        let mealTemplateIds = Set(try await s.stores.mealTemplates.allMealTemplates().map(\.id))
        let workoutTemplateIds = Set(try await s.stores.workoutTemplates.allWorkoutTemplates().map(\.id))
        let events = try await s.stores.events.allScheduledEvents()
        #expect(events.contains { $0.templateId != nil })

        for event in events {
            guard let templateId = event.templateId else { continue }   // sleep events and untemplated meals
            switch event.type {
            case .meal: #expect(mealTemplateIds.contains(templateId), "meal event \(event.title)")
            case .workout: #expect(workoutTemplateIds.contains(templateId), "workout event \(event.title)")
            case .sleep: Issue.record("a sleep event should not carry a template: \(event.title)")
            }
        }
    }

    // MARK: Dates

    @Test("nothing is dated after now, by the evening the seed's 'today' is over")
    func nothingInTheFuture() async throws {
        let s = try await Seeded.hebrewEvening.value
        #expect(try await datedAfterNow(s) == [])
    }

    @Test("seeding in the morning dates nothing after now (TS-4)")
    func morningSeedIsNotInTheFuture() async throws {
        let s = try await Seeded.englishMorning.value
        #expect(try await datedAfterNow(s) == [])
    }

    @Test("nothing is dated before the start of the history window")
    func nothingBeforeTheWindow() async throws {
        let s = try await Seeded.hebrewEvening.value
        let start = s.startOfRange
        let startInt = LocalDate(start).intValue

        let meals = try await s.stores.meals.allMeals()
        #expect(meals.allSatisfy { $0.date >= startInt })
        #expect(try await s.stores.sessions.allWorkoutSessions().allSatisfy { $0.startedAt >= start })
        // A night belongs to the day it ends on, so the first one starts the evening before.
        let sleep = try await s.stores.sleep.allSleepEntries()
        #expect(sleep.allSatisfy { ($0.endedAt ?? $0.startedAt) >= start })
        #expect(sleep.allSatisfy { $0.startedAt >= start.addingTimeInterval(-24 * 3600) })
        #expect(try await s.stores.bodyWeight.allBodyWeightEntries().allSatisfy { $0.recordedAt >= start })
        #expect(try await s.stores.events.allScheduledEvents().allSatisfy { $0.scheduledAt >= start })
    }

    @Test("the plan starts with the history and the logs are made from it (CAL-23)")
    func logsFollowThePlan() async throws {
        let s = try await Seeded.hebrewEvening.value
        let cal = Calendar.wellnessGregorian
        let events = try await s.stores.events.allScheduledEvents()
        // Recurring and starting on the window's first day: every past day has its plan.
        #expect(events.allSatisfy { $0.recurrenceType != .none })
        #expect(events.contains { cal.isDate($0.scheduledAt, inSameDayAs: s.startOfRange) })

        let ids = Set(events.map(\.id))
        let meals = try await s.stores.meals.allMeals()
        #expect(meals.allSatisfy { $0.sourceEventId.map(ids.contains) == true })
        #expect(try await s.stores.sessions.allWorkoutSessions().allSatisfy { $0.sourceEventId.map(ids.contains) == true })

        // Each link has its occurrence record, on the log's own day.
        let records = try await s.stores.occurrences.allEventOccurrences()
        for meal in meals {
            let day = LocalDate(year: meal.date / 10_000, month: meal.date / 100 % 100, day: meal.date % 100)
            #expect(records.contains { $0.linkedLogId == meal.id && $0.eventId == meal.sourceEventId && $0.date == day })
        }
    }

    // MARK: Today

    @Test("today has logged meals")
    func todayHasMeals() async throws {
        let s = try await Seeded.hebrewEvening.value
        let todays = try await s.stores.meals.allMeals().filter { $0.date == s.today }
        #expect(todays.count >= 3)
        #expect(todays.allSatisfy { !$0.items.isEmpty })
    }

    @Test("today has a finished night of sleep of at least eight hours")
    func todayHasGoodSleep() async throws {
        let s = try await Seeded.hebrewEvening.value
        let nights = try await s.stores.sleep.allSleepEntries().filter {
            guard let end = $0.endedAt else { return false }
            return end >= s.startOfToday && end <= s.now
        }
        let night = try #require(nights.first)
        #expect(nights.count == 1)
        #expect(night.endedAt!.timeIntervalSince(night.startedAt) >= 8 * 3600)
    }

    @Test("today has a finished workout")
    func todayHasWorkout() async throws {
        let s = try await Seeded.hebrewEvening.value
        let todays = try await s.stores.sessions.allWorkoutSessions().filter { $0.startedAt >= s.startOfToday }
        #expect(todays.count == 1)
        #expect(todays.first?.endedAt != nil)
        #expect(todays.first?.sets.isEmpty == false)
    }

    // MARK: Language

    @Test("a Hebrew seed names templates, foods and exercises in Hebrew")
    func hebrewNames() async throws {
        let s = try await Seeded.hebrewEvening.value
        let workoutTemplates = try await s.stores.workoutTemplates.allWorkoutTemplates().map(\.name)
        let mealTemplates = try await s.stores.mealTemplates.allMealTemplates().map(\.name)
        let foods = try await s.stores.foods.allFoods().map(\.name)
        #expect(!workoutTemplates.isEmpty && !mealTemplates.isEmpty)
        #expect(workoutTemplates.allSatisfy(hasHebrew))
        #expect(mealTemplates.allSatisfy(hasHebrew))
        #expect(foods.filter { !hasHebrew($0) } == [])
    }

    @Test("an English seed names none of them in Hebrew")
    func englishNames() async throws {
        let s = try await Seeded.englishMorning.value
        let workoutTemplates = try await s.stores.workoutTemplates.allWorkoutTemplates().map(\.name)
        let mealTemplates = try await s.stores.mealTemplates.allMealTemplates().map(\.name)
        let foods = try await s.stores.foods.allFoods().map(\.name)
        let exercises = try await s.stores.exercises.allExercises().map(\.name)
        #expect(!workoutTemplates.isEmpty && !mealTemplates.isEmpty)
        #expect((workoutTemplates + mealTemplates + foods + exercises).filter(hasHebrew) == [])
    }

    @Test("the content language lands in the injected defaults")
    func languagePreference() async throws {
        let he = try await Seeded.hebrewEvening.value
        #expect(he.defaults.string(forKey: "content_language") == "he")
        #expect(Preferences(defaults: he.defaults).contentLanguage == .hebrew)

        let en = try await Seeded.englishMorning.value
        #expect(en.defaults.string(forKey: "content_language") == "en")
    }

    // MARK: Determinism and backup

    @Test("the same now seeded into two fresh stores gives the same data")
    func deterministic() async throws {
        let a = try await Seeded.englishMorning.value
        let b = try await Seeded.englishMorningAgain.value

        #expect(try await a.stores.backupService().rowCounts() == b.stores.backupService().rowCounts())

        // Counts could match by luck; the logged intake per day should match too.
        func kcalByDay(_ s: Seeded) async throws -> [Int: Int] {
            var totals: [Int: Double] = [:]
            for meal in try await s.stores.meals.allMeals() {
                totals[meal.date, default: 0] += meal.items.reduce(0) { $0 + $1.kcal }
            }
            // Summation order differs between stores; compare to the hundredth of a kcal.
            return totals.mapValues { Int(($0 * 100).rounded()) }
        }
        let first = try await kcalByDay(a), second = try await kcalByDay(b)
        #expect(!first.isEmpty)
        #expect(first == second)
    }

    @Test("exporting the seeded data and importing it into a fresh store gives the same row counts")
    func backupRoundTrip() async throws {
        let s = try await Seeded.hebrewEvening.value
        let json = try await s.stores.backupService().exportToJSON()

        let fresh = try StoreBackend.swiftData.makeStores()
        try await fresh.backupService().importFromJSON(json)

        let before = try await s.stores.backupService().rowCounts()
        let after = try await fresh.backupService().rowCounts()
        #expect(after == before)
        #expect(after.meals > 0 && after.workoutSessions > 0 && after.hasProfile)
    }
}
#endif
