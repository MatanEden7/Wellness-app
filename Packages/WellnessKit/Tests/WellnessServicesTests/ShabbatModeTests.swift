import Testing
import Foundation
@preconcurrency import UserNotifications
import WellnessModels
import WellnessTestSupport
@testable import WellnessServices

// W2 Shabbat mode. Every date is fixed; nothing here reads the clock.
// 2026-03-13 is a Friday, 2026-03-14 a Saturday.

private func calendar(_ zone: TimeZone) -> Calendar {
    var cal = Calendar.wellnessGregorian
    cal.timeZone = zone
    return cal
}

private let jerusalem = calendar(TestZones.jerusalem)

/// Jerusalem wall-clock time.
private func il(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int = 0) -> Date {
    at(y, m, d, h, min, zone: TestZones.jerusalem)
}

@Suite("Shabbat mode — the weekly window")
struct WeeklyWindowTests {
    let window = WeeklyWindow.shabbatDefault

    @Test("the default is Friday 16:00 to Saturday 20:00")
    func defaults() {
        #expect(window == WeeklyWindow(startWeekday: 6, startHour: 16, startMinute: 0,
                                       endWeekday: 7, endHour: 20, endMinute: 0))
        #expect(window.durationMinutes == 28 * 60)
    }

    @Test("inside: from the start up to, not including, the end — across Friday midnight", arguments: [
        (13, 16, 0, true), (13, 15, 59, false), (13, 23, 59, true),
        (14, 0, 0, true), (14, 12, 0, true), (14, 19, 59, true), (14, 20, 0, false),
        (12, 18, 0, false), (15, 10, 0, false),
    ])
    func membership(day: Int, hour: Int, minute: Int, inside: Bool) {
        #expect(window.contains(il(2026, 3, day, hour, minute), calendar: jerusalem) == inside)
    }

    @Test("a window that ends after the week wraps: Saturday 22:00 to Sunday 02:00", arguments: [
        (14, 21, 59, false), (14, 22, 0, true), (14, 23, 30, true),
        (15, 1, 0, true), (15, 2, 0, false), (16, 1, 0, false),
    ])
    func wrapsTheWeek(day: Int, hour: Int, minute: Int, inside: Bool) {
        let wrap = WeeklyWindow(startWeekday: 7, startHour: 22, startMinute: 0,
                                endWeekday: 1, endHour: 2, endMinute: 0)
        #expect(wrap.durationMinutes == 4 * 60)
        #expect(wrap.contains(il(2026, 3, day, hour, minute), calendar: jerusalem) == inside)
    }

    @Test("start == end is an empty window, not a whole week")
    func emptyWindow() {
        let empty = WeeklyWindow(startWeekday: 6, startHour: 16, startMinute: 0,
                                 endWeekday: 6, endHour: 16, endMinute: 0)
        #expect(empty.durationMinutes == 0)
        #expect(!empty.contains(il(2026, 3, 13, 16), calendar: jerusalem))
    }

    @Test("DST starts on a Friday in Israel (27 March 2026): the window still opens at 16:00 local")
    func springForward() {
        #expect(!window.contains(il(2026, 3, 27, 15, 59), calendar: jerusalem))
        #expect(window.contains(il(2026, 3, 27, 16, 0), calendar: jerusalem))
        #expect(window.contains(il(2026, 3, 28, 19, 59), calendar: jerusalem))
        #expect(!window.contains(il(2026, 3, 28, 20, 0), calendar: jerusalem))
        // The end is found on the wall clock, not by adding 28 hours.
        #expect(window.firstMomentOutside(after: il(2026, 3, 27, 17), calendar: jerusalem) == il(2026, 3, 28, 20))
    }

    @Test("DST ends early Sunday (25 October 2026): the repeated hour inside a wrapping window stays inside")
    func fallBack() {
        let late = WeeklyWindow(startWeekday: 7, startHour: 22, startMinute: 0,
                                endWeekday: 1, endHour: 3, endMinute: 0)
        // 01:30 happens twice that night; both are inside.
        let first = il(2026, 10, 25, 1, 30)
        #expect(late.contains(first, calendar: jerusalem))
        #expect(late.contains(first.addingTimeInterval(3600), calendar: jerusalem))
        #expect(!late.contains(il(2026, 10, 25, 3, 0), calendar: jerusalem))
    }

    @Test("outside the window, the first moment outside is the date itself")
    func firstMomentOutsideWhenOutside() {
        let thursday = il(2026, 3, 12, 9)
        #expect(window.firstMomentOutside(after: thursday, calendar: jerusalem) == thursday)
    }
}

@Suite("Shabbat mode — preferences")
struct ShabbatPrefsTests {

    @Test("off by default, with the default window; the weekly summary is on by default")
    func defaults() {
        let prefs = NotificationPreferencesStore(defaults: TestDefaults.make()).load()
        #expect(!prefs.shabbatModeEnabled)
        #expect(prefs.shabbatWindow == .shabbatDefault)
        #expect(prefs.weeklySummaryEnabled)
        #expect(!prefs.isShabbatTime(il(2026, 3, 13, 18), calendar: jerusalem))
    }

    @Test("the switch and both edited times survive a save and load")
    func roundTrip() {
        let store = NotificationPreferencesStore(defaults: TestDefaults.make())
        var prefs = NotificationPrefs()
        prefs.shabbatModeEnabled = true
        prefs.shabbatWindow = WeeklyWindow(startWeekday: 6, startHour: 15, startMinute: 30,
                                           endWeekday: 7, endHour: 20, endMinute: 45)
        prefs.weeklySummaryEnabled = false
        store.save(prefs)
        #expect(store.load() == prefs)
    }

    @Test("a stored value out of range falls back to the default instead of a broken window")
    func invalidStoredValues() {
        let defaults = TestDefaults.make()
        defaults.set(9, forKey: "notif_shabbat_start_weekday")
        defaults.set(31, forKey: "notif_shabbat_end_hour")
        let window = NotificationPreferencesStore(defaults: defaults).load().shabbatWindow
        #expect(window.startWeekday == 6)
        #expect(window.endHour == 20)
    }
}

@Suite("Shabbat mode — reminders")
struct ShabbatExpansionTests {
    private func prefs(shabbat: Bool, _ tweak: (inout NotificationPrefs) -> Void = { _ in }) -> NotificationPrefs {
        var p = NotificationPrefs(sleepEnabled: false, shabbatModeEnabled: shabbat)
        tweak(&p)
        return p
    }

    private func daily(_ id: String, hour: Int) -> ScheduledEvent {
        ScheduledEvent(id: id, title: "x", type: .meal,
                       scheduledAt: il(2026, 3, 1, hour), recurrenceType: .daily)
    }

    private func fires(_ prefs: NotificationPrefs, _ events: [ScheduledEvent], from now: Date) -> [Date] {
        NotificationCoordinator.expand(
            events: events, prefs: prefs, language: .hebrew, now: now, cal: jerusalem, horizonDays: 3
        ).map(\.fireDate).sorted()
    }

    @Test("reminders inside the window are skipped, not moved to its end")
    func skippedNotDelayed() {
        // Thursday 09:00 → Sunday: 08:00 and 18:00 every day.
        let out = fires(prefs(shabbat: true), [daily("a", hour: 8), daily("b", hour: 18)],
                        from: il(2026, 3, 12, 9))
        #expect(out == [
            il(2026, 3, 12, 18),
            il(2026, 3, 13, 8),          // Friday morning: before the window
            il(2026, 3, 15, 8),          // Saturday 08:00, 18:00 and Friday 18:00 are gone
            il(2026, 3, 15, 18),
        ])
        #expect(!out.contains(il(2026, 3, 14, 20)))
    }

    @Test("with Shabbat mode off nothing is skipped")
    func offKeepsEverything() {
        let out = fires(prefs(shabbat: false), [daily("a", hour: 8), daily("b", hour: 18)],
                        from: il(2026, 3, 12, 9))
        #expect(out.count == 7)
    }

    @Test("a reminder that quiet hours would push into the window is skipped too")
    func quietHoursPushIn() {
        let p = prefs(shabbat: true) {
            $0.quietHoursEnabled = true
            $0.quietHoursStartHour = 15; $0.quietHoursEndHour = 17
        }
        // Friday 15:30 is outside Shabbat but in quiet hours → 17:00 Friday → inside.
        let out = fires(p, [daily("a", hour: 15)], from: il(2026, 3, 13, 9))
        #expect(!out.contains { jerusalem.isDate($0, inSameDayAs: il(2026, 3, 13, 12)) })
    }

    @Test("the synthetic daily sleep reminder respects Shabbat too")
    func sleepReminder() {
        var p = prefs(shabbat: true)
        p.sleepEnabled = true
        let out = NotificationCoordinator.expand(
            events: [], prefs: p, language: .hebrew, now: il(2026, 3, 12, 9), cal: jerusalem, horizonDays: 3
        ).map(\.fireDate)
        #expect(out.sorted() == [il(2026, 3, 12, 22), il(2026, 3, 14, 22), il(2026, 3, 15, 22)])
    }

    @Test("edited times are honoured: a window ending at 21:00 drops a Saturday 20:30 reminder")
    func editedEnd() {
        let p = prefs(shabbat: true) {
            $0.shabbatWindow.endHour = 21
        }
        let event = ScheduledEvent(id: "w", title: "x", type: .workout,
                                   scheduledAt: il(2026, 3, 14, 20, 30))
        #expect(fires(p, [event], from: il(2026, 3, 12, 9)).isEmpty)
        #expect(fires(prefs(shabbat: true), [event], from: il(2026, 3, 12, 9)) == [il(2026, 3, 14, 20, 30)])
    }
}

@Suite("Shabbat mode — snooze and rest timer")
struct ShabbatSnoozeTests {

    @Test("a snooze that would come back inside the window is dropped")
    func snoozeIntoWindow() async throws {
        let center = RecordingNotificationCenter()
        let scheduler = NotificationScheduler(center: center, calendar: jerusalem)
        try await scheduler.scheduleSnooze(
            eventId: "e", eventType: .meal, eventTitle: "x", templateId: nil, delayMinutes: 10,
            language: .hebrew, quietWindow: .shabbatDefault, now: il(2026, 3, 13, 15, 55))
        #expect(center.requests.isEmpty)
    }

    @Test("a snooze that comes back before the window is kept")
    func snoozeBeforeWindow() async throws {
        let center = RecordingNotificationCenter()
        let scheduler = NotificationScheduler(center: center, calendar: jerusalem)
        try await scheduler.scheduleSnooze(
            eventId: "e", eventType: .meal, eventTitle: "x", templateId: nil, delayMinutes: 10,
            language: .hebrew, quietWindow: .shabbatDefault, now: il(2026, 3, 13, 15, 40))
        #expect(center.requests.count == 1)
    }

    @Test("the rest timer is not affected: a reschedule with Shabbat on leaves rest_end pending")
    func restTimerUntouched() async throws {
        let center = RecordingNotificationCenter()
        let store = NotificationPreferencesStore(defaults: TestDefaults.make())
        store.save(NotificationPrefs(sleepEnabled: false, shabbatModeEnabled: true))
        let scheduler = NotificationScheduler(center: center, calendar: jerusalem)
        let saturday = il(2026, 3, 14, 11)
        try await scheduler.scheduleRestEnd(
            at: saturday.addingTimeInterval(90), title: "t", body: "b", soundEnabled: true, now: saturday)
        let coordinator = NotificationCoordinator(scheduler: scheduler, prefsStore: store)
        await coordinator.rescheduleAll(events: [], occurrences: [], language: .hebrew, now: saturday, cal: jerusalem)
        #expect(center.identifiers.contains(NotificationScheduler.restEndIdentifier))
    }
}
