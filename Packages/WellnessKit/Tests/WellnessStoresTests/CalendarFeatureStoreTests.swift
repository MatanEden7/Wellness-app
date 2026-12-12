import Testing
import Foundation
import WellnessModels
import WellnessServices
import WellnessTestSupport
@testable import WellnessStores

/// 08:00 and 23:30 of one day: day-dependent behaviour is asserted at both.
private func dayEdges(_ y: Int, _ m: Int, _ d: Int) -> [Date] {
    [at(y, m, d, 8), at(y, m, d, 23, 30)]
}

private func days(_ n: Int, from date: Date) -> Date {
    Calendar.wellnessGregorian.date(byAdding: .day, value: n, to: date)!
}

@Suite("Calendar — CalendarFeatureStore")
struct CalendarStoreTests {

    @Test("addEvent and load populates events")
    @MainActor func addAndLoad() async throws {
        let h = try StoreHarness()
        try await h.calendar.addEvent(Fixture.event(id: "e1", title: "Lunch"))
        #expect(h.calendar.events.count == 1)
        #expect(try await h.data.allScheduledEvents().map(\.id) == ["e1"])   // really stored
    }

    @Test("eventsForDate returns same-day events", arguments: dayEdges(2026, 3, 10))
    @MainActor func eventsForSameDay(now: Date) async throws {
        let store = try StoreHarness(now: now).calendar
        try await store.addEvent(Fixture.event(id: "e1", scheduledAt: now))
        #expect(store.eventsForDate(now).count == 1)
    }

    @Test("eventsForDate excludes different-day non-recurring", arguments: dayEdges(2026, 3, 10))
    @MainActor func excludesDifferentDay(now: Date) async throws {
        let store = try StoreHarness(now: now).calendar
        try await store.addEvent(Fixture.event(id: "e1", title: "Old", scheduledAt: days(-1, from: now)))
        #expect(store.eventsForDate(now).isEmpty)
        #expect(store.eventsForDate(days(-1, from: now)).count == 1)   // it IS on its own day
    }

    @Test("eventsForDate includes daily recurring", arguments: dayEdges(2026, 3, 10))
    @MainActor func dailyRecurrence(now: Date) async throws {
        let store = try StoreHarness(now: now).calendar
        try await store.addEvent(Fixture.event(id: "e1", title: "Daily", scheduledAt: days(-1, from: now), recurrence: .daily))
        #expect(store.eventsForDate(now).count == 1)
        #expect(store.eventsForDate(days(1, from: now)).count == 1)
        #expect(store.eventsForDate(days(-2, from: now)).isEmpty)       // not before it starts
    }

    @Test("eventsForDate respects recurrenceEndDate", arguments: dayEdges(2026, 3, 10))
    @MainActor func recurrenceEndDate(now: Date) async throws {
        let store = try StoreHarness(now: now).calendar
        let end = days(-5, from: now)
        try await store.addEvent(Fixture.event(
            id: "e1", title: "Expired", scheduledAt: days(-10, from: now), recurrence: .daily,
            recurrenceEndDate: end))
        #expect(store.eventsForDate(now).isEmpty)
        #expect(store.eventsForDate(end).count == 1)                    // the end day itself still shows
        #expect(store.eventsForDate(days(1, from: end)).isEmpty)        // the day after does not
    }

    @Test("eventsForDate weekly recurrence matches weekday", arguments: dayEdges(2026, 3, 10))
    @MainActor func weeklyRecurrence(now: Date) async throws {
        let store = try StoreHarness(now: now).calendar
        try await store.addEvent(Fixture.event(
            id: "e1", title: "Weekly", type: .workout, scheduledAt: days(-7, from: now), recurrence: .weekly))
        #expect(store.eventsForDate(now).count == 1)
        #expect(store.eventsForDate(days(1, from: now)).isEmpty)        // the next day is the wrong weekday
    }

    @Test("completeEvent sets status and completedAt", arguments: dayEdges(2026, 3, 10))
    @MainActor func completeEvent(now: Date) async throws {
        let store = try StoreHarness(now: now).calendar
        try await store.addEvent(Fixture.event(id: "e1", scheduledAt: now))
        try await store.completeEvent("e1")
        let completed = store.events.first { $0.id == "e1" }
        #expect(completed?.status == .completed)
        #expect(completed?.completedAt == now)         // stamped from the injected clock
    }

    @Test("deleteEvent removes from events")
    @MainActor func deleteEvent() async throws {
        let h = try StoreHarness()
        try await h.calendar.addEvent(Fixture.event(id: "e1"))
        try await h.calendar.deleteEvent(id: "e1")
        #expect(h.calendar.events.isEmpty)
        #expect(try await h.data.allScheduledEvents().isEmpty)
    }

    @Test("monthly recurrence matches day-of-month")
    @MainActor func monthlyRecurrence() async throws {
        let store = try StoreHarness().calendar
        try await store.addEvent(Fixture.event(
            id: "e1", title: "Monthly", scheduledAt: at(2026, 1, 15), recurrence: .monthly))
        #expect(store.eventsForDate(at(2026, 2, 15)).count == 1)
        #expect(store.eventsForDate(at(2026, 2, 14)).isEmpty)
    }

    @Test("updateEvent persists the edit and re-resolves which days it lands on")
    @MainActor func updateEventReResolves() async throws {
        let h = try StoreHarness()
        let store = h.calendar
        try await store.addEvent(Fixture.event(
            id: "e", title: "Breakfast", scheduledAt: at(2026, 3, 1, 8), recurrence: .daily))
        #expect(store.eventsForDate(at(2026, 3, 3)).map(\.title) == ["Breakfast"])

        // Edit it into a one-off on the 5th, with a new title.
        try await store.updateEvent(Fixture.event(
            id: "e", title: "Brunch", scheduledAt: at(2026, 3, 5, 11), recurrence: .none))

        #expect(store.events.map(\.title) == ["Brunch"])
        #expect(store.eventsForDate(at(2026, 3, 3)).isEmpty)            // no longer daily
        #expect(store.eventsForDate(at(2026, 3, 5)).map(\.title) == ["Brunch"])
        #expect(try await h.data.scheduledEvent(byId: "e")?.title == "Brunch")
        #expect(try await h.data.scheduledEvent(byId: "e")?.recurrenceType == RecurrenceType.none)
    }

    @Test("cancelAllNotifications without a coordinator changes nothing")
    @MainActor func cancelAllNotificationsWithoutCoordinator() async throws {
        let store = try StoreHarness().calendar
        try await store.addEvent(Fixture.event(id: "e"))
        await store.cancelAllNotifications()
        #expect(store.events.map(\.id) == ["e"])
        #expect(store.errorMessage == nil)
    }

    // MARK: Errors

    @Test("a failed addEvent throws, sets errorMessage and leaves the events alone")
    @MainActor func failedAddLeavesEvents() async throws {
        let h = try StoreHarness()
        let store = h.flakyCalendar()
        try await store.addEvent(Fixture.event(id: "kept"))

        h.flaky.failing = true
        await #expect(throws: InjectedFailure.self) { try await store.addEvent(Fixture.event(id: "new")) }

        #expect(store.errorMessage == "injected failure")
        #expect(store.events.map(\.id) == ["kept"])
        h.flaky.failing = false
        #expect(try await h.data.allScheduledEvents().map(\.id) == ["kept"])
    }

    @Test("a failed updateEvent throws and the event keeps its old title")
    @MainActor func failedUpdateKeepsEvent() async throws {
        let h = try StoreHarness()
        let store = h.flakyCalendar()
        try await store.addEvent(Fixture.event(id: "e", title: "Lunch"))

        h.flaky.failing = true
        await #expect(throws: InjectedFailure.self) { try await store.updateEvent(Fixture.event(id: "e", title: "Dinner")) }

        #expect(store.errorMessage != nil)
        #expect(store.events.map(\.title) == ["Lunch"])
        h.flaky.failing = false
        #expect(try await h.data.scheduledEvent(byId: "e")?.title == "Lunch")
    }

    @Test("a failed deleteEvent throws and the event stays")
    @MainActor func failedDeleteKeepsEvent() async throws {
        let h = try StoreHarness()
        let store = h.flakyCalendar()
        try await store.addEvent(Fixture.event(id: "e"))

        h.flaky.failing = true
        await #expect(throws: InjectedFailure.self) { try await store.deleteEvent(id: "e") }

        #expect(store.errorMessage != nil)
        #expect(store.events.map(\.id) == ["e"])
    }

    @Test("a failed completeEvent throws and the event stays planned")
    @MainActor func failedCompleteKeepsPlanned() async throws {
        let h = try StoreHarness()
        let store = h.flakyCalendar()
        try await store.addEvent(Fixture.event(id: "e"))

        h.flaky.failing = true
        await #expect(throws: InjectedFailure.self) { try await store.completeEvent("e") }

        #expect(store.errorMessage != nil)
        #expect(store.events.first?.status == .planned)
        #expect(store.occurrenceRecords.isEmpty)
    }

    @Test("a failed load sets errorMessage and keeps the loaded events")
    @MainActor func failedLoadKeepsEvents() async throws {
        let h = try StoreHarness()
        let store = h.flakyCalendar()
        try await store.addEvent(Fixture.event(id: "e"))

        h.flaky.failing = true
        await store.load()

        #expect(store.errorMessage == "injected failure")
        #expect(store.events.map(\.id) == ["e"])
        #expect(store.isLoading == false)
    }
}

@Suite("Calendar per-occurrence state")
struct CalendarOccurrenceStoreTests {
    private let daily = Fixture.event(
        id: "b", title: "Breakfast", type: .meal, scheduledAt: at(2026, 3, 1, 8), recurrence: .daily)

    @Test("CAL-2: completing one day's occurrence leaves every other day as it was (missed before today, planned after)")
    @MainActor func completingOneOccurrence() async throws {
        let store = try StoreHarness().calendar
        try await store.addEvent(daily)
        try await store.completeEvent("b", on: at(2026, 3, 3, 8))

        #expect(store.eventsForDate(at(2026, 3, 3, 8)).first?.status == .completed)
        #expect(store.eventsForDate(at(2026, 3, 2, 8)).first?.status == .missed)    // before today (Mar 10): CAL-21
        #expect(store.eventsForDate(at(2026, 3, 11, 8)).first?.status == .planned)
        #expect(store.events.first?.status == .planned)   // the series row is never touched
    }

    @Test
    @MainActor func reopenUndoesCompletion() async throws {
        let store = try StoreHarness().calendar
        try await store.addEvent(daily)
        try await store.completeEvent("b", on: at(2026, 3, 3, 8))
        try await store.reopenEvent("b", on: at(2026, 3, 3, 8))
        #expect(store.eventsForDate(at(2026, 3, 3, 8)).first?.status == .missed)   // a past day, not done
    }

    @Test("completeEvent, reopenEvent and deleteEvent without a date act on today", arguments: dayEdges(2026, 3, 10))
    @MainActor func undatedCallsUseToday(now: Date) async throws {
        let store = try StoreHarness(now: now).calendar
        try await store.addEvent(Fixture.event(id: "b", title: "Breakfast", scheduledAt: at(2026, 3, 1, 8), recurrence: .daily))

        try await store.completeEvent("b")
        #expect(store.eventsForDate(at(2026, 3, 10, 8)).first?.status == .completed)
        #expect(store.eventsForDate(at(2026, 3, 9, 8)).first?.status == .missed)
        #expect(store.eventsForDate(at(2026, 3, 11, 8)).first?.status == .planned)

        try await store.reopenEvent("b")
        #expect(store.eventsForDate(at(2026, 3, 10, 8)).first?.status == .planned)

        try await store.deleteEvent(id: "b", scope: .occurrence)
        #expect(store.eventsForDate(at(2026, 3, 10, 8)).isEmpty)
        #expect(store.eventsForDate(at(2026, 3, 11, 8)).count == 1)
    }

    @Test("a linked log makes the occurrence done without a separate flag (ARC-3)")
    @MainActor func linkedLogDerivesCompletion() async throws {
        let store = try StoreHarness().calendar
        try await store.addEvent(daily)
        try await store.linkLog(eventId: "b", on: at(2026, 3, 3, 8), logId: "meal-1")
        #expect(store.eventsForDate(at(2026, 3, 3, 8)).first?.status == .completed)
        try await store.unlinkLog(eventId: "b", on: at(2026, 3, 3, 8))
        #expect(store.eventsForDate(at(2026, 3, 3, 8)).first?.status == .missed)
    }

    @Test("CAL-22: editing from a day on keeps earlier days as they were and moves later records")
    @MainActor func editFromDaySplitsSeries() async throws {
        let store = try StoreHarness().calendar   // now: Mar 10
        try await store.addEvent(daily)            // Breakfast, 08:00 from Mar 1
        try await store.completeEvent("b", on: at(2026, 3, 3, 8))
        try await store.deleteEvent(id: "b", scope: .occurrence, on: at(2026, 3, 12, 8))   // a skipped later day

        var edited = daily
        edited.title = "Big breakfast"
        edited.scheduledAt = at(2026, 3, 1, 9, 30)
        try await store.updateEvent(edited, fromDay: at(2026, 3, 8, 8))

        let before = try #require(store.eventsForDate(at(2026, 3, 3, 8)).first)
        #expect(before.title == "Breakfast")
        #expect(before.status == .completed)                                   // the past completion stays
        #expect(store.eventsForDate(at(2026, 3, 7, 8)).map(\.title) == ["Breakfast"])
        let after = try #require(store.eventsForDate(at(2026, 3, 8, 8)).first)
        #expect(after.title == "Big breakfast")
        #expect(after.id != "b")
        #expect(Calendar.wellnessGregorian.component(.hour, from: after.scheduledAt) == 9)
        #expect(store.eventsForDate(at(2026, 3, 8, 8)).count == 1)               // not both series
        #expect(store.eventsForDate(at(2026, 3, 12, 8)).isEmpty)                 // the skip moved with it
        #expect(store.eventsForDate(at(2026, 3, 13, 8)).map(\.title) == ["Big breakfast"])
    }

    @Test("CAL-22: editing on the series' first day is a plain update")
    @MainActor func editFromFirstDayUpdates() async throws {
        let store = try StoreHarness().calendar
        try await store.addEvent(daily)
        var edited = daily
        edited.title = "Big breakfast"
        try await store.updateEvent(edited, fromDay: at(2026, 3, 1, 8))
        #expect(store.events.map(\.id) == ["b"])
        #expect(store.eventsForDate(at(2026, 3, 2, 8)).first?.title == "Big breakfast")
    }

    @Test("CAL-21: a past day not done is missed, today and later stay planned, one-offs too")
    @MainActor func missedIsDerived() async throws {
        let store = try StoreHarness().calendar   // now: Mar 10, 12:00
        try await store.addEvent(daily)
        try await store.addEvent(Fixture.event(id: "once", title: "Run", type: .workout, scheduledAt: at(2026, 3, 5, 18)))
        #expect(store.eventsForDate(at(2026, 3, 9, 8)).first?.status == .missed)
        #expect(store.eventsForDate(at(2026, 3, 10, 8)).first?.status == .planned)   // today: still time
        #expect(store.eventsForDate(at(2026, 3, 12, 8)).first?.status == .planned)
        #expect(store.eventsForDate(at(2026, 3, 5, 18)).first { $0.id == "once" }?.status == .missed)
    }

    @Test("CAL-20: a meal logged from the plan completes it and is not listed twice; an off-plan one is listed")
    @MainActor func historyMergesWithPlan() async throws {
        let harness = try StoreHarness()
        let store = harness.calendar
        try await store.addEvent(daily)
        let day = dateInt(2026, 3, 4)
        try await harness.data.insertMeal(Fixture.meal(id: "planned", date: day, name: "Breakfast", sourceEventId: "b",
            items: [Fixture.mealItem(id: "p1", mealId: "planned", kcal: 400, protein: 0, carbs: 0, fat: 0)]))
        try await harness.data.insertMeal(Fixture.meal(id: "snack", date: day, name: "Snack",
            items: [Fixture.mealItem(id: "s1", mealId: "snack", kcal: 150.4, protein: 0, carbs: 0, fat: 0)]))
        try await harness.data.insertWorkoutSession(Fixture.session(
            id: "w", startedAt: at(2026, 3, 4, 18), endedAt: at(2026, 3, 4, 18, 45)))

        await store.loadHistory(around: at(2026, 3, 4, 8))

        #expect(store.eventsForDate(at(2026, 3, 4, 8)).first?.status == .completed)   // done by the log
        let logs = store.unplannedLogs(on: at(2026, 3, 4, 8))
        #expect(Set(logs.map(\.id)) == ["snack", "w"])
        #expect(logs.first { $0.id == "snack" }?.kcal == 150)
        #expect(logs.first { $0.id == "w" }?.minutes == 45)
        #expect(store.unplannedLogs(on: at(2026, 3, 5, 8)).isEmpty)
        // The month's history reaches back past the first of the month, for the grid's edge days.
        try await harness.data.insertMeal(Fixture.meal(id: "feb", date: dateInt(2026, 2, 26), name: "Late Feb"))
        await store.loadHistory(around: at(2026, 3, 4, 8))
        #expect(store.unplannedLogs(on: at(2026, 2, 26, 8)).map(\.id) == ["feb"])
    }

    @Test("a one-off event completes on its own row")
    @MainActor func oneOffCompletes() async throws {
        let store = try StoreHarness().calendar
        try await store.addEvent(Fixture.event(id: "o", title: "Once", type: .workout, scheduledAt: at(2026, 3, 2, 8)))
        try await store.completeEvent("o", on: at(2026, 3, 2, 8))
        #expect(store.events.first?.status == .completed)
        #expect(store.eventsForDate(at(2026, 3, 2, 8)).first?.status == .completed)
    }

    @Test("CAL-3: deleting one occurrence keeps the series; deleting the series removes it")
    @MainActor func deleteScopes() async throws {
        let h = try StoreHarness()
        let store = h.calendar
        try await store.addEvent(daily)
        try await store.deleteEvent(id: "b", scope: .occurrence, on: at(2026, 3, 3, 8))
        #expect(store.eventsForDate(at(2026, 3, 3, 8)).isEmpty)
        #expect(store.eventsForDate(at(2026, 3, 4, 8)).count == 1)
        #expect(store.events.count == 1)

        try await store.deleteEvent(id: "b", scope: .series)
        #expect(store.events.isEmpty)
        #expect(store.eventsForDate(at(2026, 3, 4, 8)).isEmpty)
        #expect(try await h.data.allEventOccurrences().isEmpty)   // the series' skip records go with it
    }

    @Test("CAL-4: two events sharing a type and title on one day are both shown")
    @MainActor func sameTitleNotCollapsed() async throws {
        let store = try StoreHarness().calendar
        try await store.addEvent(Fixture.event(id: "g1", title: "Gym", type: .workout, scheduledAt: at(2026, 3, 2, 7)))
        try await store.addEvent(Fixture.event(id: "g2", title: "Gym", type: .workout, scheduledAt: at(2026, 3, 2, 18)))
        let day = store.eventsForDate(at(2026, 3, 2, 8))
        #expect(day.map(\.id) == ["g1", "g2"])   // both, in time order
    }

    @Test("a generated Sunday workout shows on Sundays (CAL-1, end to end)")
    @MainActor func weeklyOnTheRightDay() async throws {
        let store = try StoreHarness().calendar
        try await store.addEvent(Fixture.event(
            id: "w", title: "Push", type: .workout, scheduledAt: at(2026, 3, 1, 7),
            recurrence: .weekly, recurrenceDays: [1]))
        #expect(store.eventsForDate(at(2026, 3, 8, 8)).count == 1)
        #expect(store.eventsForDate(at(2026, 3, 9, 8)).isEmpty)
    }

    @Test("PERF-3: the month map agrees with per-day lookup and clamps Jan 31")
    @MainActor func monthMap() async throws {
        let store = try StoreHarness().calendar
        try await store.addEvent(Fixture.event(
            id: "m", title: "Bill", type: .meal, scheduledAt: at(2026, 1, 31, 8), recurrence: .monthly))
        try await store.addEvent(daily)
        let map = store.monthMap(for: at(2026, 2, 10))
        #expect(map.count == 28)
        for (d, events) in map {
            #expect(events.map(\.id) == store.eventsForDate(d.startOfDay()).map(\.id))
        }
        #expect(map[LocalDate(year: 2026, month: 2, day: 28)]?.contains { $0.id == "m" } == true)
        #expect(map[LocalDate(year: 2026, month: 2, day: 27)]?.contains { $0.id == "m" } == false)
    }
}

// MARK: - Notifications through the real coordinator

/// A calendar store wired to a real `NotificationCoordinator` whose notification center is
/// the recording fake, so what a mutation schedules or cancels can be read back.
///
/// The store hands its own clock to the coordinator, so the horizon is fixed: at
/// `referenceNow` (noon) a daily 08:00 event has `dailyCount` occurrences ahead of it.
@MainActor
private struct NotifiedCalendar {
    let center = RecordingNotificationCenter()
    let harness: StoreHarness

    var store: CalendarFeatureStore { harness.calendar }

    init(language: AppLanguage = .english) throws {
        let prefs = NotificationPreferencesStore(defaults: TestDefaults.make())
        prefs.save(NotificationPrefs(sleepEnabled: false))       // no synthetic sleep reminder
        let coordinator = NotificationCoordinator(
            scheduler: NotificationScheduler(center: center, calendar: .wellnessGregorian),
            prefsStore: prefs)
        harness = try StoreHarness(language: language, coordinator: coordinator)
    }

    func ids(prefix: String) -> [String] { center.identifiers.filter { $0.hasPrefix(prefix) } }
}

/// Today's 08:00 has already passed at noon, so the 60-day horizon holds the next 60 days.
private let dailyCount = NotificationCoordinator.horizonDays

private func dailyReminder(_ id: String, title: String = "Lunch") -> ScheduledEvent {
    Fixture.event(id: id, title: title, type: .meal, scheduledAt: at(2026, 3, 1, 8), recurrence: .daily)
}

@Suite("Calendar — notifications")
struct CalendarNotificationTests {

    @Test("adding a recurring event schedules its occurrence requests")
    @MainActor func addSchedules() async throws {
        let rig = try NotifiedCalendar()
        try await rig.store.addEvent(dailyReminder("ev1"))

        let scheduled = rig.ids(prefix: "occ_ev1_")
        #expect(scheduled.count == dailyCount)
        #expect(scheduled.count == rig.center.requests.count)             // nothing else was scheduled
        #expect(Set(scheduled).count == scheduled.count)                  // one request per day
        let first = try #require(rig.center.requests.first)
        #expect(first.title == "🍽️ Lunch")
        #expect(first.category == "meal_category")
        #expect(first.userInfo["eventId"] == "ev1")
        #expect(rig.center.requests.allSatisfy { $0.triggerComponents?.hour == 8 && $0.triggerComponents?.minute == 0 })
    }

    @Test("editing an event reschedules it with the new copy")
    @MainActor func updateReschedules() async throws {
        let rig = try NotifiedCalendar()
        try await rig.store.addEvent(dailyReminder("ev1", title: "Lunch"))
        try await rig.store.updateEvent(dailyReminder("ev1", title: "Brunch"))

        #expect(rig.center.requests.count == dailyCount)             // replaced, not doubled
        #expect(rig.center.requests.allSatisfy { $0.title == "🍽️ Brunch" })
    }

    @Test("the content language reaches the scheduled text")
    @MainActor func languageIsUsed() async throws {
        let rig = try NotifiedCalendar(language: .hebrew)
        try await rig.store.addEvent(Fixture.event(
            id: "run", title: "ריצה", type: .workout, scheduledAt: at(2026, 3, 1, 18), recurrence: .daily))
        #expect(rig.center.requests.first?.title == "💪 זמן להתאמן")
    }

    @Test("deleting the series cancels its requests and snoozes, and leaves other events' alone")
    @MainActor func deleteCancels() async throws {
        let rig = try NotifiedCalendar()
        try await rig.store.addEvent(dailyReminder("ev1"))
        try await rig.store.addEvent(dailyReminder("ev2"))
        rig.center.seed("snooze_ev1_x")                                    // a snooze reschedule would not touch
        rig.center.seed("snooze_ev2_x")
        #expect(!rig.ids(prefix: "occ_ev1_").isEmpty)

        try await rig.store.deleteEvent(id: "ev1")

        #expect(rig.ids(prefix: "occ_ev1_").isEmpty)
        #expect(!rig.center.identifiers.contains("snooze_ev1_x"))
        #expect(rig.ids(prefix: "occ_ev2_").count == dailyCount)
        #expect(rig.center.identifiers.contains("snooze_ev2_x"))
    }

    @Test("deleting a one-off event cancels its requests too")
    @MainActor func deleteOneOffCancels() async throws {
        let rig = try NotifiedCalendar()
        try await rig.store.addEvent(Fixture.event(id: "once", scheduledAt: at(2026, 3, 10, 13)))
        rig.center.seed("snooze_once_x")
        try await rig.store.deleteEvent(id: "once")
        #expect(!rig.center.identifiers.contains("snooze_once_x"))
    }

    @Test("deleting one occurrence of a series leaves its requests and snoozes (CAL-3)")
    @MainActor func deleteOccurrenceKeepsSeries() async throws {
        let rig = try NotifiedCalendar()
        try await rig.store.addEvent(dailyReminder("ev1"))
        rig.center.seed("snooze_ev1_x")

        try await rig.store.deleteEvent(id: "ev1", scope: .occurrence, on: at(2026, 3, 10, 8))

        #expect(rig.ids(prefix: "occ_ev1_").count == dailyCount)
        #expect(rig.center.identifiers.contains("snooze_ev1_x"))           // cancel(forEvent:) was not called
    }

    @Test("cancelAllNotifications clears the pipeline's requests and leaves a rest_end request and snoozes alone")
    @MainActor func cancelAll() async throws {
        let rig = try NotifiedCalendar()
        try await rig.store.addEvent(dailyReminder("ev1"))
        try await rig.store.addEvent(dailyReminder("ev2"))
        rig.center.seed("rest_end")
        rig.center.seed("snooze_ev1_x")
        #expect(!rig.ids(prefix: "occ_").isEmpty)

        await rig.store.cancelAllNotifications()

        #expect(Set(rig.center.identifiers) == ["rest_end", "snooze_ev1_x"])
        #expect(rig.store.events.map(\.id).sorted() == ["ev1", "ev2"])      // the events themselves stay
        #expect(rig.store.errorMessage == nil)
    }

    @Test("rescheduleNotifications rebuilds the requests after they were cleared")
    @MainActor func rescheduleRebuilds() async throws {
        let rig = try NotifiedCalendar()
        try await rig.store.addEvent(dailyReminder("ev1"))
        await rig.store.cancelAllNotifications()
        #expect(rig.center.requests.isEmpty)

        await rig.store.rescheduleNotifications()

        #expect(rig.ids(prefix: "occ_ev1_").count == dailyCount)
    }
    @Test("the foreground reschedule skips when nothing changed, and rebuilds after a cancel-all (PERF-3)")
    @MainActor func rescheduleIfChanged() async throws {
        let rig = try NotifiedCalendar()
        try await rig.store.addEvent(dailyReminder("ev1"))
        await rig.store.rescheduleNotifications()
        // Same inputs: the pending requests are trusted, not rebuilt.
        rig.center.removeAllPendingRequests()
        await rig.store.rescheduleNotificationsIfChanged()
        #expect(rig.center.requests.isEmpty)

        // A cancel-all forgets the last inputs, so the next foreground rebuilds.
        await rig.store.cancelAllNotifications()
        await rig.store.rescheduleNotificationsIfChanged()
        #expect(rig.ids(prefix: "occ_ev1_").count == dailyCount)
    }
}
