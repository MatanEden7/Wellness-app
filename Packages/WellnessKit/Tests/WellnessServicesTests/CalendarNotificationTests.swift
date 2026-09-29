import Testing
import Foundation
import WellnessModels
import WellnessCatalog
import WellnessDomain
@testable import WellnessPersistence
@testable import WellnessServices

// All dates are fixed; nothing here reads the clock.

private let cal = Calendar.wellnessGregorian

private func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 8, _ min: Int = 0) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

private func day(_ y: Int, _ m: Int, _ d: Int) -> LocalDate { LocalDate(year: y, month: m, day: d) }

// MARK: - LocalDate

@Suite("LocalDate")
struct LocalDateTests {
    @Test func roundTripsAndOrders() {
        let d = LocalDate(at(2026, 3, 1, 23, 59))
        #expect(d == day(2026, 3, 1))
        #expect(d < day(2026, 3, 2))
        #expect(d.adding(days: 31) == day(2026, 4, 1))
        #expect(d.description == "2026-03-01")
        #expect(d.intValue == 20260301)
    }

    @Test func weekdayIsCalendarNativeSundayFirst() {
        #expect(day(2026, 3, 1).weekday() == 1)   // Sunday
        #expect(day(2026, 3, 7).weekday() == 7)   // Saturday
    }

    @Test func codableRoundTrip() throws {
        let data = try JSONEncoder().encode(day(2026, 3, 1))
        #expect(try JSONDecoder().decode(LocalDate.self, from: data) == day(2026, 3, 1))
    }
}

// MARK: - RecurrenceMatcher (CAL-1, CAL-7)

@Suite("Recurrence matching")
struct RecurrenceMatcherTests {
    @Test("CAL-1: a generated Sunday workout (weekday 1) lands on Sundays, not Mondays")
    func weeklyUsesCalendarWeekdays() {
        let e = ScheduledEvent(
            id: "w", title: "Push", type: .workout, scheduledAt: at(2026, 3, 1, 7),
            recurrenceType: .weekly, recurrenceDays: [1]
        )
        #expect(RecurrenceMatcher.occurs(e, on: day(2026, 3, 8)))    // Sunday
        #expect(!RecurrenceMatcher.occurs(e, on: day(2026, 3, 9)))   // Monday (the old off-by-one)
        #expect(!RecurrenceMatcher.occurs(e, on: day(2026, 2, 22)))  // before the series starts
    }

    @Test func weeklyWithoutDaysFollowsStartWeekday() {
        let e = ScheduledEvent(id: "w", title: "x", type: .workout, scheduledAt: at(2026, 3, 4),
                               recurrenceType: .weekly)
        #expect(RecurrenceMatcher.occurs(e, on: day(2026, 3, 11)))
        #expect(!RecurrenceMatcher.occurs(e, on: day(2026, 3, 12)))
    }

    @Test("CAL-7: a Jan 31 monthly event clamps to the last day of short months")
    func monthlyClamps() {
        let e = ScheduledEvent(id: "m", title: "x", type: .meal, scheduledAt: at(2026, 1, 31),
                               recurrenceType: .monthly)
        #expect(RecurrenceMatcher.occurs(e, on: day(2026, 2, 28)))
        #expect(!RecurrenceMatcher.occurs(e, on: day(2026, 2, 27)))
        #expect(RecurrenceMatcher.occurs(e, on: day(2026, 3, 31)))
        #expect(RecurrenceMatcher.occurs(e, on: day(2026, 4, 30)))
        #expect(!RecurrenceMatcher.occurs(e, on: day(2026, 4, 29)))
    }

    @Test func customIntervalAndEndDate() {
        var e = ScheduledEvent(id: "c", title: "x", type: .meal, scheduledAt: at(2026, 3, 1),
                               recurrenceType: .custom, customInterval: 3)
        #expect(RecurrenceMatcher.occurs(e, on: day(2026, 3, 4)))
        #expect(!RecurrenceMatcher.occurs(e, on: day(2026, 3, 5)))
        e.recurrenceEndDate = at(2026, 3, 5)
        #expect(!RecurrenceMatcher.occurs(e, on: day(2026, 3, 7)))
    }

    @Test func occurrenceCompletionDerivesFromLink() {
        let linked = EventOccurrence(eventId: "e", date: day(2026, 3, 1), status: .completed, linkedLogId: "log")
        #expect(linked.isCompleted)
        #expect(linked.id == "e|2026-03-01")
        #expect(!EventOccurrence(eventId: "e", date: day(2026, 3, 1), status: .skipped, linkedLogId: "log").isCompleted)
    }
}

// MARK: - Notification expansion (NTF-2, NTF-8, GAP-9)

@Suite("Notification expansion")
struct NotificationExpansionTests {
    private func prefs(_ tweak: (inout NotificationPrefs) -> Void = { _ in }) -> NotificationPrefs {
        var p = NotificationPrefs(sleepEnabled: false)
        tweak(&p)
        return p
    }

    private let daily = ScheduledEvent(
        id: "d", title: "Lunch", type: .meal, scheduledAt: at(2026, 3, 1, 8), recurrenceType: .daily
    )

    @Test("NTF-2: a daily event created earlier keeps firing on later days")
    func dailyExpandsAcrossDays() {
        let now = at(2026, 3, 1, 9)
        let out = NotificationCoordinator.expand(events: [daily], prefs: prefs(), language: .english, now: now, horizonDays: 5)
        // Today's 08:00 has passed; the next five days remain.
        #expect(out.count == 5)
        #expect(out.map(\.day) == (2...6).map { day(2026, 3, $0) })
        #expect(out.first?.fireDate == at(2026, 3, 2, 8))
    }

    @Test func skippedAndCompletedOccurrencesDoNotFire() {
        let state = [
            EventOccurrence(eventId: "d", date: day(2026, 3, 2), status: .skipped),
            EventOccurrence(eventId: "d", date: day(2026, 3, 3), status: .completed),
        ]
        let out = NotificationCoordinator.expand(
            events: [daily], occurrences: state, prefs: prefs(), language: .english,
            now: at(2026, 3, 1, 9), horizonDays: 4
        )
        #expect(out.map(\.day) == [day(2026, 3, 4), day(2026, 3, 5)])
    }

    @Test func disabledTypeIsNotScheduled() {
        let out = NotificationCoordinator.expand(
            events: [daily], prefs: prefs { $0.mealsEnabled = false }, language: .english,
            now: at(2026, 3, 1, 9), horizonDays: 5
        )
        #expect(out.isEmpty)
    }

    @Test("NTF-8: lead time already past falls back to the event time instead of dropping")
    func leadTimeFallsBack() {
        let once = ScheduledEvent(id: "o", title: "x", type: .workout, scheduledAt: at(2026, 3, 2, 8))
        let p = prefs { $0.workoutLeadTime = 60 }
        let soon = NotificationCoordinator.expand(events: [once], prefs: p, language: .english, now: at(2026, 3, 2, 7, 30))
        #expect(soon.first?.fireDate == at(2026, 3, 2, 8))
        let early = NotificationCoordinator.expand(events: [once], prefs: p, language: .english, now: at(2026, 3, 2, 6))
        #expect(early.first?.fireDate == at(2026, 3, 2, 7))
        let past = NotificationCoordinator.expand(events: [once], prefs: p, language: .english, now: at(2026, 3, 2, 9))
        #expect(past.isEmpty)
    }

    @Test("NTF-8: quiet hours are checked at the fire time and deferred, not dropped")
    func quietHoursDefer() {
        let early = ScheduledEvent(id: "q", title: "x", type: .meal, scheduledAt: at(2026, 3, 2, 6, 30))
        let p = prefs { $0.quietHoursEnabled = true }   // 22:00 - 07:00
        let out = NotificationCoordinator.expand(events: [early], prefs: p, language: .english, now: at(2026, 3, 1, 12))
        #expect(out.first?.fireDate == at(2026, 3, 2, 7))
    }

    @Test("GAP-9: the sleep reminder time drives a daily reminder when no sleep event exists")
    func sleepReminderFromPrefs() {
        var p = NotificationPrefs()
        p.sleepReminderHour = 21; p.sleepReminderMinute = 30
        let out = NotificationCoordinator.expand(events: [], prefs: p, language: .hebrew, now: at(2026, 3, 1, 9), horizonDays: 2)
        #expect(out.count == 3)
        #expect(out.first?.fireDate == at(2026, 3, 1, 21, 30))
        #expect(out.first?.event.title == "שינה")
        #expect(out.first?.event.id == NotificationCoordinator.sleepReminderEventId)

        // A sleep event on the calendar owns the reminder — no double up.
        let sleep = ScheduledEvent(id: "s", title: "Sleep", type: .sleep, scheduledAt: at(2026, 3, 1, 22), recurrenceType: .daily)
        let owned = NotificationCoordinator.expand(events: [sleep], prefs: p, language: .english, now: at(2026, 3, 1, 9), horizonDays: 2)
        #expect(owned.allSatisfy { $0.event.id == "s" })
    }

    @Test func requestIdentifiersAreNamespacedAwayFromSnoozeAndRestTimer() {
        let id = NotificationScheduler.occurrenceIdentifier(eventId: "abc", date: day(2026, 3, 1))
        #expect(id == "occ_abc_2026-03-01")
        #expect(id.hasPrefix(NotificationScheduler.occurrencePrefix))
        #expect(!NotificationScheduler.restTimerNotificationId.hasPrefix(NotificationScheduler.occurrencePrefix))
        #expect(!"\(NotificationScheduler.snoozePrefix)abc_x".hasPrefix(NotificationScheduler.occurrencePrefix))
    }
}

// MARK: - Setup flags (SET-1, SET-3)

@Suite("Setup flags")
struct SetupFlagsTests {
    private func defaults() -> UserDefaults { UserDefaults(suiteName: "test-setup-\(UUID())")! }

    @Test("SET-1: setup counts as done only once the flag is written")
    func flagLifecycle() {
        let d = defaults()
        #expect(!SetupFlags.isSetupComplete(d))
        SetupFlags.markSetupComplete(d)
        #expect(SetupFlags.isSetupComplete(d))
        SetupFlags.resetSetup(d)
        #expect(!SetupFlags.isSetupComplete(d))
    }

    @Test("SET-2: schedule generation defaults on, and an explicit no is honored")
    func scheduleToggle() {
        let d = defaults()
        #expect(SetupFlags.wantsSchedule(d))
        d.set(false, forKey: SetupFlags.wantsScheduleKey)
        #expect(!SetupFlags.wantsSchedule(d))
    }

    @Test("SET-3: an explicit English choice on a Hebrew device stays English")
    func explicitEnglishWins() {
        let d = defaults()
        #expect(SetupFlags.resolvedContentLanguage(d, preferredLanguages: ["he-IL"]) == .hebrew)
        SetupFlags.applyLanguage(.english, defaults: d)
        #expect(SetupFlags.resolvedContentLanguage(d, preferredLanguages: ["he-IL"]) == .english)
        #expect(d.stringArray(forKey: "AppleLanguages") == ["en"])   // SET-9: UI follows the same choice
    }

    @Test func unsetFollowsDevice() {
        #expect(SetupFlags.resolvedContentLanguage(defaults(), preferredLanguages: ["en-US"]) == .english)
    }
}

// MARK: - Preferences overrides (GAP-2 / ARC-5)

@Test func goalOverridesFallBackToDerivedTargets() {
    let prefs = Preferences(defaults: UserDefaults(suiteName: "test-prefs-\(UUID())")!)
    var profile = UserProfile(sex: "male", ageYears: 30, heightCm: 180, weightKg: 80,
                              goal: "maintenance", activityLevel: "moderate", trainingDaysPerWeek: 3)
    profile.calorieTarget = 2400; profile.proteinTargetG = 150; profile.carbsTargetG = 250; profile.fatTargetG = 70

    #expect(prefs.effectiveTargets(for: profile) == EffectiveTargets(kcal: 2400, protein: 150, carbs: 250, fat: 70))
    prefs.calorieOverride = 3000
    prefs.proteinOverride = 5      // clamped to the 10 g floor
    let t = prefs.effectiveTargets(for: profile)
    #expect(t.kcal == 3000 && t.protein == 10 && t.carbs == 250)
    prefs.clearGoalOverrides()
    #expect(prefs.effectiveTargets(for: profile).kcal == 2400)
}

// MARK: - Schedule generation (CAL-1 companion, CAL-9)

@Suite("Calendar schedule generator")
struct ScheduleGeneratorTests {
    private let profile = UserProfile(sex: "male", ageYears: 30, heightCm: 180, weightKg: 80,
                                      goal: "maintenance", activityLevel: "moderate", trainingDaysPerWeek: 3)

    private func build(includeSleep: Bool = true, meals: Int = 3) -> [ScheduledEvent] {
        var counter = 0
        let workouts = (0..<3).map { CalendarScheduleGenerator.WorkoutTemplateRef(id: "w\($0)", name: "W\($0)", origin: .generated) }
        let mealRefs = (0..<meals).map { CalendarScheduleGenerator.MealTemplateRef(id: "m\($0)", name: "M\($0)", origin: .generated) }
        return CalendarScheduleGenerator(profile: profile).buildSchedule(
            workoutTemplates: workouts, mealTemplates: mealRefs, now: at(2026, 3, 4, 10),
            includeSleep: includeSleep, makeId: { counter += 1; return "id\(counter)" }
        )
    }

    @Test("generated weekly workouts start on the weekday they claim")
    func workoutStartsOnItsWeekday() {
        for e in build().filter({ $0.type == .workout }) {
            #expect(e.recurrenceDays == [cal.component(.weekday, from: e.scheduledAt)])
            #expect(RecurrenceMatcher.occurs(e, on: LocalDate(e.scheduledAt)))
            #expect(RecurrenceMatcher.occurs(e, on: LocalDate(e.scheduledAt).adding(days: 7)))
            #expect(!RecurrenceMatcher.occurs(e, on: LocalDate(e.scheduledAt).adding(days: 8)))
        }
    }

    @Test("a regeneration rebuild can leave out the sleep event")
    func sleepOptional() {
        #expect(build().contains { $0.type == .sleep })
        #expect(!build(includeSleep: false).contains { $0.type == .sleep })
    }

    @Test("CAL-9: an exhausted template pool no longer wraps around to earlier templates")
    func noWraparound() {
        let meals = build(meals: 2).filter { $0.type == .meal }
        #expect(meals.count == 3)
        #expect(meals.map(\.templateId) == ["m0", "m1", nil])
    }
}

// MARK: - Regeneration (SET-6)

private func stores() -> (food: InMemoryFoodStore, exercise: InMemoryExerciseStore,
                          meal: InMemoryMealTemplateStore, workout: InMemoryWorkoutTemplateStore,
                          event: InMemoryScheduledEventStore) {
    (InMemoryFoodStore(), InMemoryExerciseStore(), InMemoryMealTemplateStore(),
     InMemoryWorkoutTemplateStore(), InMemoryScheduledEventStore())
}

@Test func regenerationKeepsFavoritesAndRepairsDanglingEvents() async throws {
    let s = stores()
    for f in Catalog.foods { try await s.food.insertFood(f.toFoodItem(language: .english)) }
    for e in Catalog.exercises { try await s.exercise.insertExercise(e.toExercise(language: .english)) }
    let profile = SetupEngine.createUserProfile(
        sex: "male", ageYears: 30, heightCm: 180, weightKg: 82,
        goal: "muscle_gain", activityLevel: "moderate", trainingDaysPerWeek: 3,
        trainingExperience: "intermediate", equipment: ["dumbbells", "barbell_rack"],
        dietType: "omnivore", mealCountPerDay: "3"
    )
    let regen = ContentRegenerationService(
        food: s.food, mealTemplate: s.meal, workoutTemplate: s.workout, exercise: s.exercise, event: s.event
    )

    let first = try await regen.regenerateDetailed(profile: profile, language: .english, now: at(2026, 3, 4, 10))
    #expect(!first.scheduleRebuilt)   // nothing pointed at the old templates yet

    // Star the first workout, give the calendar events pointing at the templates, plus a user event.
    var starred = try await s.workout.allWorkoutTemplates().first { $0.id == first.workouts[0].id }!
    starred.isFavorite = true
    try await s.workout.updateWorkoutTemplate(starred)
    try await s.event.insertScheduledEvent(ScheduledEvent(
        id: "gen", title: "Old", type: .workout, scheduledAt: at(2026, 3, 4, 7),
        recurrenceType: .weekly, templateId: first.workouts[0].id))
    try await s.event.insertScheduledEvent(ScheduledEvent(
        id: "mine", title: "Yoga", type: .workout, scheduledAt: at(2026, 3, 4, 18)))

    let second = try await regen.regenerateDetailed(profile: profile, language: .english, now: at(2026, 3, 4, 10))
    #expect(second.scheduleRebuilt)

    let events = try await s.event.allScheduledEvents()
    let templateIds = Set(try await s.workout.allWorkoutTemplates().map(\.id))
        .union(try await s.meal.allMealTemplates().map(\.id))
    #expect(events.contains { $0.id == "mine" })                 // user event untouched
    #expect(!events.contains { $0.id == "gen" })                 // stale event replaced
    #expect(events.allSatisfy { $0.templateId == nil || templateIds.contains($0.templateId!) })   // nothing dangling
    #expect(!events.contains { $0.type == .sleep })              // no second sleep reminder
    let workouts = try await s.workout.allWorkoutTemplates()
    #expect(workouts.first { $0.id == second.workouts[0].id }?.isFavorite == true)   // favorite carried over
}

@Test func languageSwitchLeavesUserRenamesAlone() async throws {
    let s = stores()
    let starter = Catalog.foods[0]
    var renamed = starter.toFoodItem(language: .english)
    renamed.name = "My own name"
    try await s.food.insertFood(renamed)
    let untouched = Catalog.foods[1]
    try await s.food.insertFood(untouched.toFoodItem(language: .english))

    let service = ContentLanguageService(
        food: s.food, exercise: s.exercise, mealTemplate: s.meal, workoutTemplate: s.workout,
        event: s.event, profile: InMemoryUserProfileStore()
    )
    _ = try await service.switchTo(.hebrew)

    let foods = try await s.food.allFoods()
    #expect(foods.first { $0.id == starter.id }?.name == "My own name")
    #expect(foods.first { $0.id == untouched.id }?.name == untouched.nameHe)
}
