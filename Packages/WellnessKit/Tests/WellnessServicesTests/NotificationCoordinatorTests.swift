import Testing
import Foundation
@preconcurrency import UserNotifications
import WellnessModels
import WellnessTestSupport
@testable import WellnessServices

/// The real coordinator over the recording center, with preferences on an isolated
/// `UserDefaults` suite. Sleep reminders are off unless a test turns them on, so the
/// synthetic daily reminder does not mix into every count.
private struct Rig {
    let center = RecordingNotificationCenter()
    let prefsStore = NotificationPreferencesStore(defaults: TestDefaults.make())
    let coordinator: NotificationCoordinator

    init(_ prefs: NotificationPrefs = NotificationPrefs(sleepEnabled: false)) {
        coordinator = NotificationCoordinator(
            scheduler: NotificationScheduler(center: center, calendar: .wellnessGregorian),
            prefsStore: prefsStore)
        prefsStore.save(prefs)
    }

    @discardableResult
    func reschedule(
        _ events: [ScheduledEvent], occurrences: [EventOccurrence] = [],
        language: AppLanguage = .english, now: Date
    ) async -> Int {
        await coordinator.rescheduleAll(events: events, occurrences: occurrences, language: language, now: now)
    }
}

/// 2026-03-10 is a Tuesday (weekday 3, Sunday-first).
private func tuesdayLunch(_ id: String = "ev1") -> ScheduledEvent {
    Fixture.event(id: id, title: "Lunch", type: .meal, scheduledAt: at(2026, 3, 3, 13),
                  recurrence: .weekly, recurrenceDays: [3])
}

private func ids(_ center: RecordingNotificationCenter, prefix: String) -> [String] {
    center.identifiers.filter { $0.hasPrefix(prefix) }.sorted()
}

@Suite("NotificationCoordinator — rescheduleAll")
struct RescheduleAllTests {

    @Test("it schedules every occurrence in the 60-day horizon and returns how many")
    func schedulesTheHorizon() async {
        let rig = Rig()
        let count = await rig.reschedule([tuesdayLunch()], now: at(2026, 3, 10, 8))

        // Tuesdays at offsets 0, 7, … 56 days from the 10th; the 11th Tuesday is day 63.
        #expect(count == 9)
        let scheduled = ids(rig.center, prefix: "occ_")
        #expect(scheduled.count == 9)
        #expect(scheduled.first == "occ_ev1_2026-03-10")
        #expect(scheduled.last == "occ_ev1_2026-05-05")
        #expect(rig.center.request("occ_ev1_2026-03-17")?.triggerComponents
                == DateComponents(year: 2026, month: 3, day: 17, hour: 13, minute: 0, second: 0))
    }

    @Test("today's occurrence is skipped once its time has passed", arguments: [
        (at(2026, 3, 10, 8), true), (at(2026, 3, 10, 23, 30), false),
    ])
    func todayDependsOnTheTime(now: Date, todayScheduled: Bool) async {
        let rig = Rig()
        await rig.reschedule([tuesdayLunch()], now: now)
        #expect(rig.center.identifiers.contains("occ_ev1_2026-03-10") == todayScheduled)
        #expect(rig.center.identifiers.contains("occ_ev1_2026-03-17"))
    }

    @Test("it cancels only the requests it owns before scheduling: stale occurrences and legacy ids go; snooze, rest_end and strangers stay")
    func cancelsOwnRequestsFirst() async {
        let rig = Rig()
        rig.center.seed("occ_gone_2026-03-09")          // from an earlier plan
        rig.center.seed("ev1")                          // legacy bare id of a current event
        rig.center.seed("snooze_ev1_abc")
        rig.center.seed("rest_end")
        rig.center.seed("someone-elses")

        let count = await rig.reschedule([tuesdayLunch()], now: at(2026, 3, 10, 8))

        let left = Set(rig.center.identifiers)
        #expect(!left.contains("occ_gone_2026-03-09"))
        #expect(!left.contains("ev1"))
        #expect(left.isSuperset(of: ["snooze_ev1_abc", "rest_end", "someone-elses"]))
        #expect(left.contains("occ_ev1_2026-03-10"))     // the new plan is there, so cancelling came first
        #expect(count == 9)
        #expect(left.count == 9 + 3)
    }

    @Test("a legacy id of an event that is not in the plan is left alone")
    func legacyIdOfUnknownEventKept() async {
        let rig = Rig()
        rig.center.seed("unrelated-legacy")
        await rig.reschedule([tuesdayLunch()], now: at(2026, 3, 10, 8))
        #expect(rig.center.identifiers.contains("unrelated-legacy"))
    }

    @Test("rescheduling twice gives the same pending set, not a doubled one")
    func idempotent() async {
        let rig = Rig()
        await rig.reschedule([tuesdayLunch()], now: at(2026, 3, 10, 8))
        let first = Set(rig.center.identifiers)
        let second = await rig.reschedule([tuesdayLunch()], now: at(2026, 3, 10, 8))
        #expect(Set(rig.center.identifiers) == first)
        #expect(rig.center.requests.count == 9 && second == 9)
    }

    @Test("an empty plan clears the pipeline's requests and schedules nothing")
    func emptyPlan() async {
        let rig = Rig()
        await rig.reschedule([tuesdayLunch()], now: at(2026, 3, 10, 8))
        let count = await rig.reschedule([], now: at(2026, 3, 10, 8))
        #expect(count == 0)
        #expect(rig.center.requests.isEmpty)
    }

    @Test("more than 64 due occurrences schedule exactly 64: the earliest by fire time")
    func capsAtMaxPending() async {
        let rig = Rig()
        let now = at(2026, 3, 10, 8)
        // Two daily events: 07:00 (today's already past, so 60 occurrences) and 19:00 (61): 121 in all.
        let morning = Fixture.event(id: "am", type: .workout, scheduledAt: at(2026, 3, 1, 7), recurrence: .daily)
        let evening = Fixture.event(id: "pm", type: .meal, scheduledAt: at(2026, 3, 1, 19), recurrence: .daily)

        let count = await rig.reschedule([morning, evening], now: now)

        // The expected set is computed here, by hand, not by calling the production expansion.
        var due: [(fire: Date, id: String)] = []
        for offset in 0...60 {
            let day = Calendar.wellnessGregorian.date(byAdding: .day, value: offset, to: at(2026, 3, 10, 0))!
            let label = LocalDate(day).description
            for (id, hour) in [("am", 7), ("pm", 19)] {
                let fire = Calendar.wellnessGregorian.date(bySettingHour: hour, minute: 0, second: 0, of: day)!
                if fire > now { due.append((fire, "occ_\(id)_\(label)")) }
            }
        }
        #expect(due.count == 121)
        let expected = Set(due.sorted { $0.fire < $1.fire }.prefix(NotificationCoordinator.maxPending).map(\.id))

        #expect(NotificationCoordinator.maxPending == 64)
        #expect(count == 64)
        #expect(rig.center.requests.count == 64)
        #expect(Set(rig.center.identifiers) == expected)
    }

    @Test("a request the center rejects is skipped: the rest are scheduled and the count excludes it")
    func partialFailure() async {
        let rig = Rig()
        rig.center.failOnAdd { $0 == "occ_ev1_2026-03-17" }

        let count = await rig.reschedule([tuesdayLunch()], now: at(2026, 3, 10, 8))

        #expect(count == 8)
        #expect(rig.center.requests.count == 8)
        #expect(!rig.center.identifiers.contains("occ_ev1_2026-03-17"))
        #expect(rig.center.identifiers.contains("occ_ev1_2026-03-24"))   // later ones still went through
    }

    @Test("a center that rejects everything yields a count of zero rather than a crash")
    func totalFailure() async {
        let rig = Rig()
        rig.center.failOnAdd { _ in true }
        #expect(await rig.reschedule([tuesdayLunch()], now: at(2026, 3, 10, 8)) == 0)
        #expect(rig.center.requests.isEmpty)
    }

    @Test("completed and skipped occurrences are not scheduled")
    func recordsAreHonoured() async {
        let rig = Rig()
        let records = [
            Fixture.occurrence(eventId: "ev1", date: LocalDate(year: 2026, month: 3, day: 17), status: .completed, linkedLogId: "log"),
            Fixture.occurrence(eventId: "ev1", date: LocalDate(year: 2026, month: 3, day: 24), status: .skipped),
        ]
        let count = await rig.reschedule([tuesdayLunch()], occurrences: records, now: at(2026, 3, 10, 8))
        #expect(count == 7)
        #expect(!rig.center.identifiers.contains("occ_ev1_2026-03-17"))
        #expect(!rig.center.identifiers.contains("occ_ev1_2026-03-24"))
        #expect(rig.center.identifiers.contains("occ_ev1_2026-03-31"))
    }

    @Test("an event that is no longer planned is not scheduled", arguments: [EventStatus.completed, .missed])
    func inactiveEvents(status: EventStatus) async {
        let rig = Rig()
        var event = tuesdayLunch()
        event.status = status
        #expect(await rig.reschedule([event], now: at(2026, 3, 10, 8)) == 0)
    }
}

@Suite("NotificationCoordinator — preferences end to end")
struct CoordinatorPreferenceTests {
    private let lunch = Fixture.event(id: "meal", title: "Lunch", type: .meal, scheduledAt: at(2026, 3, 10, 13))
    private let run = Fixture.event(id: "run", title: "Run", type: .workout, scheduledAt: at(2026, 3, 10, 18))
    private let now = at(2026, 3, 10, 8)

    @Test("a disabled event type schedules nothing, and the others still do")
    func disabledType() async {
        let rig = Rig(NotificationPrefs(mealsEnabled: false, sleepEnabled: false))
        let count = await rig.reschedule([lunch, run], now: now)
        #expect(count == 1)
        #expect(rig.center.identifiers == ["occ_run_2026-03-10"])
    }

    @Test("every type disabled schedules nothing")
    func allDisabled() async {
        let rig = Rig(NotificationPrefs(mealsEnabled: false, workoutsEnabled: false, sleepEnabled: false))
        #expect(await rig.reschedule([lunch, run], now: now) == 0)
        #expect(rig.center.requests.isEmpty)
    }

    @Test("sound follows the preference", arguments: [true, false])
    func sound(enabled: Bool) async {
        let rig = Rig(NotificationPrefs(sleepEnabled: false, soundEnabled: enabled))
        await rig.reschedule([lunch], now: now)
        #expect(rig.center.requests.map(\.hasSound) == [enabled])
    }

    @Test("each type's own lead time moves its fire time")
    func leadTimes() async {
        let rig = Rig(NotificationPrefs(sleepEnabled: false, mealLeadTime: 60, workoutLeadTime: 15))
        await rig.reschedule([lunch, run], now: now)
        #expect(rig.center.request("occ_meal_2026-03-10")?.triggerComponents?.hour == 12)
        #expect(rig.center.request("occ_meal_2026-03-10")?.triggerComponents?.minute == 0)
        #expect(rig.center.request("occ_run_2026-03-10")?.triggerComponents?.hour == 17)
        #expect(rig.center.request("occ_run_2026-03-10")?.triggerComponents?.minute == 45)
    }

    @Test("quiet hours defer a reminder to the end of the quiet window")
    func quietHours() async {
        let early = Fixture.event(id: "early", type: .meal, scheduledAt: at(2026, 3, 10, 6, 30))
        let rig = Rig(NotificationPrefs(sleepEnabled: false, quietHoursEnabled: true))   // 22:00–07:00
        await rig.reschedule([early], now: at(2026, 3, 10, 5))
        let comps = rig.center.request("occ_early_2026-03-10")?.triggerComponents
        #expect(comps?.hour == 7 && comps?.minute == 0)
    }

    @Test("the language reaches the notification text", arguments: [
        (AppLanguage.english, "💪 Workout Time"), (.hebrew, "💪 זמן להתאמן"),
    ])
    func language(language: AppLanguage, title: String) async {
        let rig = Rig()
        await rig.reschedule([run], language: language, now: now)
        #expect(rig.center.request("occ_run_2026-03-10")?.title == title)
    }

    @Test("GAP-9: with sleep reminders on and no sleep event, a daily reminder is scheduled at the preferred time")
    func sleepReminder() async {
        let rig = Rig(NotificationPrefs(sleepEnabled: true, sleepReminderHour: 21, sleepReminderMinute: 30))
        let count = await rig.reschedule([], now: at(2026, 3, 10, 8))
        #expect(count == 61)                                         // today through day 60
        let first = rig.center.request("occ_sleep-reminder_2026-03-10")
        #expect(first?.triggerComponents?.hour == 21 && first?.triggerComponents?.minute == 30)
        #expect(first?.category == "sleep_category")
    }

    @Test("a sleep event on the calendar owns the reminder: no second one is added")
    func sleepEventOwnsReminder() async {
        let rig = Rig(NotificationPrefs(sleepEnabled: true))
        let sleep = Fixture.event(id: "my-sleep", title: "Sleep", type: .sleep, scheduledAt: at(2026, 3, 10, 22, 30))
        await rig.reschedule([sleep], now: at(2026, 3, 10, 8))
        #expect(rig.center.identifiers == ["occ_my-sleep_2026-03-10"])
    }
}

@Suite("NotificationCoordinator — cancelling")
struct CoordinatorCancelTests {

    @Test("cancel(forEvent:) drops that event's occurrences, legacy id and snoozes, and no other event's")
    func cancelForEvent() async {
        let rig = Rig()
        await rig.reschedule([tuesdayLunch("ev1"), tuesdayLunch("ev2")], now: at(2026, 3, 10, 8))
        rig.center.seed("snooze_ev1_x")
        rig.center.seed("snooze_ev2_x")
        rig.center.seed("ev1")

        await rig.coordinator.cancel(forEvent: "ev1")

        #expect(ids(rig.center, prefix: "occ_ev1_").isEmpty)
        #expect(!rig.center.identifiers.contains("snooze_ev1_x"))
        #expect(!rig.center.identifiers.contains("ev1"))
        #expect(ids(rig.center, prefix: "occ_ev2_").count == 9)
        #expect(rig.center.identifiers.contains("snooze_ev2_x"))
    }

    @Test("cancelAllEventRequests drops every occurrence request and leaves snooze and rest_end alone")
    func cancelAll() async {
        let rig = Rig()
        await rig.reschedule([tuesdayLunch("ev1"), tuesdayLunch("ev2")], now: at(2026, 3, 10, 8))
        rig.center.seed("snooze_ev1_x")
        rig.center.seed("rest_end")

        await rig.coordinator.cancelAllEventRequests()

        #expect(Set(rig.center.identifiers) == ["snooze_ev1_x", "rest_end"])
    }
}
