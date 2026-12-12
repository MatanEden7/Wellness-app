import Testing
import Foundation
@preconcurrency import UserNotifications
import WellnessModels
import WellnessTestSupport
@testable import WellnessServices

// W1 scheduling. Jerusalem wall clock; 2026-03-14 and 2026-03-28 are Saturdays.

private let jerusalem: Calendar = {
    var cal = Calendar.wellnessGregorian
    cal.timeZone = TestZones.jerusalem
    return cal
}()

private func il(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int = 0) -> Date {
    at(y, m, d, h, min, zone: TestZones.jerusalem)
}

@Suite("Weekly summary — when it fires")
struct WeeklySummarySlotTests {
    private func slot(_ now: Date, _ tweak: (inout NotificationPrefs) -> Void = { _ in })
        -> NotificationCoordinator.WeeklySummarySlot? {
        var prefs = NotificationPrefs()
        tweak(&prefs)
        return NotificationCoordinator.nextWeeklySummary(after: now, prefs: prefs, cal: jerusalem)
    }

    @Test("Saturday 21:00 of this week")
    func saturdayNight() throws {
        let s = try #require(slot(il(2026, 3, 12, 9)))
        #expect(s.fireDate == il(2026, 3, 14, 21))
        #expect(s.saturday == LocalDate(year: 2026, month: 3, day: 14))
    }

    @Test("at or after 21:00 on Saturday the next one is a week later")
    func strictlyAfterNow() throws {
        #expect(try #require(slot(il(2026, 3, 14, 20, 59))).fireDate == il(2026, 3, 14, 21))
        #expect(try #require(slot(il(2026, 3, 14, 21))).fireDate == il(2026, 3, 21, 21))
    }

    @Test("off: nothing")
    func off() {
        #expect(slot(il(2026, 3, 12, 9)) { $0.weeklySummaryEnabled = false } == nil)
    }

    @Test("never inside Shabbat: a later end of Shabbat moves it to that end")
    func afterShabbat() throws {
        #expect(try #require(slot(il(2026, 3, 12, 9)) { $0.shabbatModeEnabled = true }).fireDate
                == il(2026, 3, 14, 21))
        let late = try #require(slot(il(2026, 3, 12, 9)) {
            $0.shabbatModeEnabled = true
            $0.shabbatWindow.endHour = 21; $0.shabbatWindow.endMinute = 40
        })
        #expect(late.fireDate == il(2026, 3, 14, 21, 40))
    }

    @Test("quiet hours over Saturday night move it to Sunday morning, still about the same week")
    func quietHours() throws {
        let s = try #require(slot(il(2026, 3, 12, 9)) {
            $0.quietHoursEnabled = true
            $0.quietHoursStartHour = 20; $0.quietHoursEndHour = 7
        })
        #expect(s.fireDate == il(2026, 3, 15, 7))
        #expect(s.saturday == LocalDate(year: 2026, month: 3, day: 14))
    }

    @Test("the Saturday after Israel's Friday DST change still fires at 21:00 local")
    func dst() throws {
        #expect(try #require(slot(il(2026, 3, 26, 9))).fireDate == il(2026, 3, 28, 21))
    }
}

@Suite("Weekly summary — the request")
struct WeeklySummaryRequestTests {
    private let week = LocalDate(year: 2026, month: 3, day: 14)

    @Test("one request weekly_<saturday> with the copy given, opening Analytics")
    func request() async throws {
        let center = RecordingNotificationCenter()
        let scheduler = NotificationScheduler(center: center, calendar: jerusalem)
        try await scheduler.scheduleWeeklySummary(
            week: week, at: il(2026, 3, 14, 21), title: "T", body: "B", soundEnabled: true, now: il(2026, 3, 12, 9))
        let r = try #require(center.request("weekly_2026-03-14"))
        #expect(r.title == "T")
        #expect(r.body == "B")
        #expect(r.triggerComponents == DateComponents(year: 2026, month: 3, day: 14, hour: 21, minute: 0, second: 0))
        #expect(r.userInfo == ["deepLink": "wellness://analytics"])
        #expect(r.category == NotificationScheduler.weeklySummaryCategoryId)   // hidden on a locked screen
        #expect(NotificationScheduler.deepLink(in: ["deepLink": "wellness://analytics"]) == .analytics)
        #expect(NotificationScheduler.deepLink(in: ["eventId": "x"]) == nil)
    }

    @Test("a new summary replaces the pending one; event reschedules leave it alone")
    func singleSlot() async throws {
        let center = RecordingNotificationCenter()
        let scheduler = NotificationScheduler(center: center, calendar: jerusalem)
        let now = il(2026, 3, 12, 9)
        try await scheduler.scheduleWeeklySummary(
            week: week, at: il(2026, 3, 14, 21), title: "a", body: "a", soundEnabled: true, now: now)
        try await scheduler.scheduleWeeklySummary(
            week: week.adding(days: 7), at: il(2026, 3, 21, 21), title: "b", body: "b", soundEnabled: true, now: now)
        #expect(center.identifiers == ["weekly_2026-03-21"])
        await scheduler.cancelEventRequests()
        #expect(center.identifiers == ["weekly_2026-03-21"])
    }

    @Test("a fire time already past schedules nothing")
    func past() async throws {
        let center = RecordingNotificationCenter()
        let scheduler = NotificationScheduler(center: center, calendar: jerusalem)
        try await scheduler.scheduleWeeklySummary(
            week: week, at: il(2026, 3, 14, 21), title: "a", body: "a", soundEnabled: true, now: il(2026, 3, 14, 22))
        #expect(center.requests.isEmpty)
    }

    @Test("the coordinator clears the pending summary when there is nothing to say")
    func coordinatorClears() async throws {
        let center = RecordingNotificationCenter()
        let store = NotificationPreferencesStore(defaults: TestDefaults.make())
        let coordinator = NotificationCoordinator(
            scheduler: NotificationScheduler(center: center, calendar: jerusalem), prefsStore: store)
        let now = il(2026, 3, 12, 9)
        let slot = coordinator.nextWeeklySummary(now: now, cal: jerusalem)
        #expect(await coordinator.scheduleWeeklySummary(slot, title: "t", body: "b", now: now))
        #expect(center.identifiers == ["weekly_2026-03-14"])
        #expect(!(await coordinator.scheduleWeeklySummary(slot, title: nil, body: nil, now: now)))
        #expect(center.requests.isEmpty)
    }
}
