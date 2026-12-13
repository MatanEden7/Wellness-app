import Foundation
import Testing
import WellnessModels
import WellnessTestSupport
@testable import WellnessServices
@testable import WellnessStores

@Suite("Intermittent fasting — end-of-fast notification")
struct FastingNotificationTests {
    private var jerusalem: Calendar {
        var c = Calendar.wellnessGregorian
        c.timeZone = TestZones.jerusalem
        return c
    }

    private func il(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int = 0) -> Date {
        at(y, m, d, h, min, zone: TestZones.jerusalem)
    }

    @Test("one fasting_end request at the fire time, replacing an earlier one, with no category")
    func schedules() async throws {
        let center = RecordingNotificationCenter()
        let scheduler = NotificationScheduler(center: center, calendar: jerusalem)
        let now = il(2026, 3, 10, 20)
        try await scheduler.scheduleFastingEnd(at: il(2026, 3, 11, 10), title: "x", body: "y",
                                               soundEnabled: true, now: now)
        try await scheduler.scheduleFastingEnd(at: il(2026, 3, 11, 12), title: "Done", body: "16 h",
                                               soundEnabled: false, now: now)
        #expect(center.identifiers == [NotificationScheduler.fastingEndIdentifier])
        let r = try #require(center.request(NotificationScheduler.fastingEndIdentifier))
        #expect(r.title == "Done" && r.body == "16 h")
        #expect(r.triggerComponents == DateComponents(year: 2026, month: 3, day: 11, hour: 12, minute: 0, second: 0))
        #expect(r.category == "")
        #expect(!r.hasSound)

        scheduler.cancelFastingEnd()
        #expect(center.identifiers.isEmpty)
    }

    @Test("an end already past, or inside Shabbat mode's window, posts nothing")
    func skipped() async throws {
        let center = RecordingNotificationCenter()
        let scheduler = NotificationScheduler(center: center, calendar: jerusalem)
        try await scheduler.scheduleFastingEnd(at: il(2026, 3, 10, 7), title: "t", body: "b",
                                               soundEnabled: true, now: il(2026, 3, 10, 8))
        #expect(center.identifiers.isEmpty)
        // Saturday 14 March 2026, 11:00 — inside the default Shabbat window.
        try await scheduler.scheduleFastingEnd(at: il(2026, 3, 14, 11), title: "t", body: "b", soundEnabled: true,
                                               quietWindow: .shabbatDefault, now: il(2026, 3, 13, 12))
        #expect(center.identifiers.isEmpty)
        // Without Shabbat mode the same end is posted.
        try await scheduler.scheduleFastingEnd(at: il(2026, 3, 14, 11), title: "t", body: "b", soundEnabled: true,
                                               now: il(2026, 3, 13, 12))
        #expect(center.identifiers == [NotificationScheduler.fastingEndIdentifier])
    }

    @Test("the production notifier uses the copy, the sound setting and Shabbat mode")
    func notifier() async throws {
        let center = RecordingNotificationCenter()
        let prefs = NotificationPreferencesStore(defaults: TestDefaults.make())
        prefs.save(NotificationPrefs(soundEnabled: false))
        let start = il(2026, 3, 10, 20)
        let notifier = FastingEndNotifier(
            scheduler: NotificationScheduler(center: center, calendar: jerusalem), prefs: prefs,
            now: { start }, copy: { hours in ("Fast complete", "\(hours) hours") })
        let session = FastingSession(startedAt: start, targetMinutes: 18 * 60, preset: .eighteenSix, updatedAt: start)
        await notifier.schedule(session)
        let r = try #require(center.request(NotificationScheduler.fastingEndIdentifier))
        #expect(r.body == "18 hours")
        #expect(!r.hasSound)
        await notifier.cancel()
        #expect(center.identifiers.isEmpty)

        // Shabbat mode on and the fast ends on Saturday morning: nothing is posted.
        prefs.save(NotificationPrefs(shabbatModeEnabled: true))
        let friday = il(2026, 3, 13, 20)
        let shabbat = FastingEndNotifier(
            scheduler: NotificationScheduler(center: center, calendar: jerusalem), prefs: prefs,
            now: { friday }, copy: { _ in ("t", "b") })
        await shabbat.schedule(FastingSession(startedAt: friday, targetMinutes: 960, preset: .sixteenEight,
                                              updatedAt: friday))
        #expect(center.identifiers.isEmpty)
    }

    @Test("a reschedule of calendar reminders leaves fasting_end pending")
    func survivesEventReschedule() async throws {
        let center = RecordingNotificationCenter()
        let scheduler = NotificationScheduler(center: center, calendar: jerusalem)
        try await scheduler.scheduleFastingEnd(at: il(2026, 3, 11, 12), title: "t", body: "b",
                                               soundEnabled: true, now: il(2026, 3, 10, 20))
        await scheduler.cancelEventRequests()
        #expect(center.identifiers == [NotificationScheduler.fastingEndIdentifier])
    }
}
