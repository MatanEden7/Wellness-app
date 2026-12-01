import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessServices

// NTF-2, NTF-8, GAP-9. All dates fixed; nothing here reads the clock.

private func day(_ y: Int, _ m: Int, _ d: Int) -> LocalDate { LocalDate(year: y, month: m, day: d) }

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
