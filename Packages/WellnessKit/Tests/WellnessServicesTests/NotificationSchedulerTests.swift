import Testing
import Foundation
@preconcurrency import UserNotifications
import WellnessModels
import WellnessTestSupport
@testable import WellnessServices

/// A scheduler over a recording center and the production calendar (fixed so trigger
/// components do not depend on the machine's calendar settings).
private struct Rig {
    let center = RecordingNotificationCenter()
    let scheduler: NotificationScheduler

    init(calendar: Calendar = .wellnessGregorian) {
        scheduler = NotificationScheduler(center: center, calendar: calendar)
    }
}

/// What a calendar trigger holds for a fire time: the six fields the scheduler matches on.
private func components(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int, _ s: Int = 0) -> DateComponents {
    DateComponents(year: y, month: m, day: d, hour: h, minute: min, second: s)
}

private let now = at(2026, 3, 10, 8)

// MARK: - scheduleEvent

@Suite("NotificationScheduler — scheduleEvent")
struct ScheduleEventTests {

    @Test("the identifier is occ_<eventId>_<yyyy-MM-dd> of the event's own day, at either end of it", arguments: [
        at(2026, 3, 10, 8, 30), at(2026, 3, 10, 23, 30),
    ])
    func identifier(scheduledAt: Date) async throws {
        let rig = Rig()
        try await rig.scheduler.scheduleEvent(
            Fixture.event(id: "ev1", scheduledAt: scheduledAt), language: .english, now: at(2026, 3, 10, 8))
        #expect(rig.center.identifiers == ["occ_ev1_2026-03-10"])
    }

    @Test("the fire time is the event time in the scheduler's calendar")
    func fireTime() async throws {
        let rig = Rig()
        try await rig.scheduler.scheduleEvent(
            Fixture.event(id: "ev1", scheduledAt: at(2026, 3, 10, 13, 5)), language: .english, now: now)
        #expect(rig.center.request("occ_ev1_2026-03-10")?.triggerComponents == components(2026, 3, 10, 13, 5))
    }

    @Test("the trigger is expressed in the scheduler's time zone, not the machine's")
    func triggerZone() async throws {
        let instant = at(2026, 3, 10, 13, 0, zone: TestZones.utc)
        var utc = Calendar.wellnessGregorian; utc.timeZone = TestZones.utc
        var tokyo = Calendar.wellnessGregorian; tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!

        let a = Rig(calendar: utc), b = Rig(calendar: tokyo)
        try await a.scheduler.scheduleEvent(Fixture.event(id: "e", scheduledAt: instant), language: .english, now: at(2026, 3, 9))
        try await b.scheduler.scheduleEvent(Fixture.event(id: "e", scheduledAt: instant), language: .english, now: at(2026, 3, 9))

        #expect(a.center.requests.first?.triggerComponents?.hour == 13)
        #expect(b.center.requests.first?.triggerComponents?.hour == 22)   // UTC+9
    }

    @Test("the category matches the event type", arguments: [
        (EventType.meal, "meal_category"), (.workout, "workout_category"), (.sleep, "sleep_category"),
    ])
    func category(type: EventType, expected: String) async throws {
        let rig = Rig()
        try await rig.scheduler.scheduleEvent(
            Fixture.event(id: "e", type: type, scheduledAt: at(2026, 3, 10, 13)), language: .english, now: now)
        #expect(rig.center.requests.first?.category == expected)
        #expect(NotificationScheduler.categoryId(for: type) == expected)
    }

    @Test("the payload carries event id, type, template and title, and parsePayload reads it back")
    func payloadRoundTrips() async throws {
        let rig = Rig()
        let event = Fixture.event(id: "ev1", title: "Leg day", type: .workout,
                                  scheduledAt: at(2026, 3, 10, 18), templateId: "tpl-9")
        try await rig.scheduler.scheduleEvent(event, language: .english, now: now)

        let info = try #require(rig.center.requests.first?.userInfo)
        #expect(info == ["eventId": "ev1", "eventType": "workout", "templateId": "tpl-9", "eventTitle": "Leg day"])

        let parsed = try #require(NotificationScheduler.parsePayload(info))
        #expect(parsed.type == .workout && parsed.eventId == "ev1")
        #expect(parsed.templateId == "tpl-9" && parsed.title == "Leg day")
    }

    @Test("an event without a template stores an empty template id, which parses back as nil")
    func noTemplate() async throws {
        let rig = Rig()
        try await rig.scheduler.scheduleEvent(
            Fixture.event(id: "ev1", scheduledAt: at(2026, 3, 10, 13)), language: .english, now: now)
        let info = try #require(rig.center.requests.first?.userInfo)
        #expect(info["templateId"] == "")
        #expect(NotificationScheduler.parsePayload(info)?.templateId == nil)
    }

    @Test("a payload missing its type or id is rejected, and an unknown type too", arguments: [
        ["eventId": "e"], ["eventType": "meal"], ["eventId": "e", "eventType": "yoga"],
    ])
    func parseRejects(info: [String: String]) {
        #expect(NotificationScheduler.parsePayload(info) == nil)
    }

    @Test("sound follows the flag", arguments: [true, false])
    func sound(enabled: Bool) async throws {
        let rig = Rig()
        try await rig.scheduler.scheduleEvent(
            Fixture.event(scheduledAt: at(2026, 3, 10, 13)), soundEnabled: enabled, language: .english, now: now)
        #expect(rig.center.requests.first?.hasSound == enabled)
    }

    @Test("lead time moves the fire time earlier")
    func leadTime() async throws {
        let rig = Rig()
        try await rig.scheduler.scheduleEvent(
            Fixture.event(id: "e", scheduledAt: at(2026, 3, 10, 13, 0)),
            leadTimeMinutes: 45, language: .english, now: now)
        #expect(rig.center.request("occ_e_2026-03-10")?.triggerComponents == components(2026, 3, 10, 12, 15))
    }

    @Test("NTF-8: a lead time that has already passed falls back to the event's own time")
    func leadTimePassedFallsBack() async throws {
        let rig = Rig()
        // 13:00 event, 60 min lead, it is 12:30: 12:00 is gone but 13:00 is not.
        try await rig.scheduler.scheduleEvent(
            Fixture.event(id: "e", scheduledAt: at(2026, 3, 10, 13)),
            leadTimeMinutes: 60, language: .english, now: at(2026, 3, 10, 12, 30))
        #expect(rig.center.request("occ_e_2026-03-10")?.triggerComponents == components(2026, 3, 10, 13, 0))
    }

    @Test("a lead time that lands exactly on now also falls back to the event time")
    func leadTimeEqualsNow() async throws {
        let rig = Rig()
        try await rig.scheduler.scheduleEvent(
            Fixture.event(id: "e", scheduledAt: at(2026, 3, 10, 13)),
            leadTimeMinutes: 30, language: .english, now: at(2026, 3, 10, 12, 30))
        #expect(rig.center.request("occ_e_2026-03-10")?.triggerComponents == components(2026, 3, 10, 13, 0))
    }

    @Test("an event whose time has passed is not scheduled, even with a lead time", arguments: [0, 30])
    func pastEvent(lead: Int) async throws {
        let rig = Rig()
        try await rig.scheduler.scheduleEvent(
            Fixture.event(scheduledAt: at(2026, 3, 10, 8)),
            leadTimeMinutes: lead, language: .english, now: at(2026, 3, 10, 8, 0))   // exactly now is past
        #expect(rig.center.requests.isEmpty)
    }

    @Test("a failing center makes scheduleEvent throw")
    func centerFailurePropagates() async {
        let rig = Rig()
        rig.center.failOnAdd { _ in true }
        await #expect(throws: RecordingNotificationCenter.AddFailure.self) {
            try await rig.scheduler.scheduleEvent(
                Fixture.event(scheduledAt: at(2026, 3, 10, 13)), language: .english, now: now)
        }
    }

    @Test("scheduling the same event twice leaves one request, not two")
    func idempotent() async throws {
        let rig = Rig()
        let event = Fixture.event(id: "e", scheduledAt: at(2026, 3, 10, 13))
        try await rig.scheduler.scheduleEvent(event, language: .english, now: now)
        try await rig.scheduler.scheduleEvent(event, language: .english, now: now)
        #expect(rig.center.identifiers == ["occ_e_2026-03-10"])
    }
}

// MARK: - Copy

@Suite("NotificationScheduler — notification copy")
struct NotificationCopyTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let language: AppLanguage
        let type: EventType
        let eventTitle: String
        let title: String
        let body: String
        var testDescription: String { "\(language) \(type)" }
    }

    static let cases: [Case] = [
        Case(language: .english, type: .meal, eventTitle: "Lunch", title: "🍽️ Lunch", body: "Time for Lunch"),
        Case(language: .hebrew, type: .meal, eventTitle: "ארוחת צהריים", title: "🍽️ ארוחת צהריים", body: "הגיע הזמן לארוחת צהריים"),
        Case(language: .english, type: .workout, eventTitle: "Push", title: "💪 Workout Time", body: "Time for Push"),
        Case(language: .hebrew, type: .workout, eventTitle: "דחיפה", title: "💪 זמן להתאמן", body: "הגיע הזמן לדחיפה"),
        Case(language: .english, type: .sleep, eventTitle: "Sleep", title: "😴 Time for Sleep",
             body: "Start winding down for a good night's sleep"),
        Case(language: .hebrew, type: .sleep, eventTitle: "שינה", title: "😴 זמן לישון",
             body: "זה הזמן להתחיל להירגע לקראת שינה טובה"),
    ]

    @Test("scheduleEvent writes the title and body in the event's language", arguments: cases)
    func scheduleEventCopy(c: Case) async throws {
        let rig = Rig()
        try await rig.scheduler.scheduleEvent(
            Fixture.event(title: c.eventTitle, type: c.type, scheduledAt: at(2026, 3, 10, 13)),
            language: c.language, now: now)
        let request = try #require(rig.center.requests.first)
        #expect(request.title == c.title)
        #expect(request.body == c.body)
    }

    @Test("scheduleOccurrence writes the same copy", arguments: cases)
    func occurrenceCopy(c: Case) async throws {
        let rig = Rig()
        try await rig.scheduler.scheduleOccurrence(
            Fixture.event(title: c.eventTitle, type: c.type),
            occurrenceDate: LocalDate(year: 2026, month: 3, day: 11), fireDate: at(2026, 3, 11, 13),
            language: c.language)
        let request = try #require(rig.center.requests.first)
        #expect(request.title == c.title)
        #expect(request.body == c.body)
    }

    @Test("a snooze writes the same copy", arguments: cases)
    func snoozeCopy(c: Case) async throws {
        let rig = Rig()
        try await rig.scheduler.scheduleSnooze(
            eventId: "e", eventType: c.type, eventTitle: c.eventTitle, templateId: nil,
            delayMinutes: 10, language: c.language)
        let request = try #require(rig.center.requests.first)
        #expect(request.title == c.title)
        #expect(request.body == c.body)
    }
}

// MARK: - scheduleOccurrence

@Suite("NotificationScheduler — scheduleOccurrence")
struct ScheduleOccurrenceTests {

    @Test("the identifier uses the occurrence's own date, the trigger uses the given fire date")
    func ownDate() async throws {
        let rig = Rig()
        // A series that started on the 10th, firing on the 14th, 30 minutes early.
        let event = Fixture.event(id: "ev1", scheduledAt: at(2026, 3, 10, 13), recurrence: .daily)
        try await rig.scheduler.scheduleOccurrence(
            event, occurrenceDate: LocalDate(year: 2026, month: 3, day: 14),
            fireDate: at(2026, 3, 14, 12, 30), language: .english)

        #expect(rig.center.identifiers == ["occ_ev1_2026-03-14"])
        #expect(rig.center.requests.first?.triggerComponents == components(2026, 3, 14, 12, 30))
    }

    @Test("it does not check the fire date against the clock: the coordinator already did")
    func noPastCheck() async throws {
        let rig = Rig()
        try await rig.scheduler.scheduleOccurrence(
            Fixture.event(id: "ev1"), occurrenceDate: LocalDate(year: 2020, month: 1, day: 1),
            fireDate: at(2020, 1, 1, 8), language: .english)
        #expect(rig.center.identifiers == ["occ_ev1_2020-01-01"])
    }

    @Test("sound follows the flag, and the payload is the event's", arguments: [true, false])
    func soundAndPayload(enabled: Bool) async throws {
        let rig = Rig()
        try await rig.scheduler.scheduleOccurrence(
            Fixture.event(id: "ev1", title: "Oats", type: .meal, templateId: "t1"),
            occurrenceDate: LocalDate(year: 2026, month: 3, day: 11), fireDate: at(2026, 3, 11, 8),
            soundEnabled: enabled, language: .english)
        let request = try #require(rig.center.requests.first)
        #expect(request.hasSound == enabled)
        #expect(request.userInfo == ["eventId": "ev1", "eventType": "meal", "templateId": "t1", "eventTitle": "Oats"])
        #expect(request.category == "meal_category")
    }
}

// MARK: - Cancelling

@Suite("NotificationScheduler — cancelling")
struct CancelTests {
    private func occurrence(_ rig: Rig, _ id: String, _ day: Int) async throws {
        try await rig.scheduler.scheduleOccurrence(
            Fixture.event(id: id), occurrenceDate: LocalDate(year: 2026, month: 3, day: day),
            fireDate: at(2026, 3, day, 13), language: .english)
    }

    private func snooze(_ rig: Rig, _ id: String) async throws {
        try await rig.scheduler.scheduleSnooze(
            eventId: id, eventType: .meal, eventTitle: "x", templateId: nil, delayMinutes: 10, language: .english)
    }

    @Test("FIX-1: cancelEventRequests removes occ_ requests and the named legacy ids, and leaves snoozes, rest_end and strangers")
    func cancelEventRequestsScope() async throws {
        let rig = Rig()
        try await occurrence(rig, "a", 11)
        try await occurrence(rig, "b", 12)
        try await snooze(rig, "a")
        try await rig.scheduler.scheduleRestEnd(
            at: at(2026, 3, 10, 12, 1), title: "Rest", body: "Go", soundEnabled: true, now: now)
        rig.center.seed("legacy-id")        // a pre-occurrence request: a bare event id
        rig.center.seed("someone-elses")

        await rig.scheduler.cancelEventRequests(legacyEventIds: ["legacy-id"])

        let left = Set(rig.center.identifiers)
        #expect(left.contains("rest_end"))
        #expect(left.contains("someone-elses"))
        #expect(left.contains { $0.hasPrefix("snooze_a_") })
        #expect(!left.contains { $0.hasPrefix("occ_") })
        #expect(!left.contains("legacy-id"))
        #expect(left.count == 3)
    }

    @Test("without legacy ids a bare id is not touched")
    func bareIdKeptWithoutLegacyList() async throws {
        let rig = Rig()
        try await occurrence(rig, "a", 11)
        rig.center.seed("legacy-id")
        await rig.scheduler.cancelEventRequests()
        #expect(rig.center.identifiers == ["legacy-id"])
    }

    @Test("with nothing owned pending, cancelEventRequests removes nothing")
    func cancelEventRequestsNothing() async {
        let rig = Rig()
        rig.center.seed("rest_end")
        await rig.scheduler.cancelEventRequests()
        #expect(rig.center.removals.isEmpty)
        #expect(rig.center.identifiers == ["rest_end"])
    }

    @Test("an event whose id is another's plus \"_…\" keeps its requests (TS-5)")
    func underscoreIdsDontCollide() async throws {
        let rig = Rig()
        try await occurrence(rig, "a", 11)
        try await occurrence(rig, "a_b", 11)
        try await snooze(rig, "a_b")
        await rig.scheduler.cancelAllRequests(forEvent: "a")
        let left = Set(rig.center.identifiers)
        #expect(left.contains("occ_a_b_2026-03-11"))
        #expect(left.contains { $0.hasPrefix("snooze_a_b_") })
        #expect(!left.contains("occ_a_2026-03-11"))
    }

    @Test("cancelAllRequests(forEvent:) removes that event's occurrences, legacy id and snoozes, and nothing of another event, even one whose id starts with it")
    func cancelAllRequestsForEvent() async throws {
        let rig = Rig()
        try await occurrence(rig, "a", 11)
        try await occurrence(rig, "a", 12)
        try await occurrence(rig, "ab", 11)      // "a" is a prefix of "ab"
        try await snooze(rig, "a")
        try await snooze(rig, "ab")
        rig.center.seed("a")                     // legacy request for "a"
        rig.center.seed("ab")
        rig.center.seed("rest_end")

        await rig.scheduler.cancelAllRequests(forEvent: "a")

        let left = Set(rig.center.identifiers)
        #expect(left.contains("occ_ab_2026-03-11"))
        #expect(left.contains { $0.hasPrefix("snooze_ab_") })
        #expect(left.contains("ab"))
        #expect(left.contains("rest_end"))
        #expect(!left.contains { $0.hasPrefix("occ_a_") })
        #expect(!left.contains { $0.hasPrefix("snooze_a_") })
        #expect(!left.contains("a"))
        #expect(left.count == 4)
    }

    @Test("cancelEvent removes exactly the bare id it is given")
    func cancelEvent() async throws {
        let rig = Rig()
        rig.center.seed("ev1")
        rig.center.seed("ev2")
        try await occurrence(rig, "ev1", 11)
        rig.scheduler.cancelEvent("ev1")
        #expect(Set(rig.center.identifiers) == ["ev2", "occ_ev1_2026-03-11"])
    }

    @Test("pendingCount counts everything pending, and cancelAll clears it all")
    func pendingCountAndCancelAll() async throws {
        let rig = Rig()
        try await occurrence(rig, "a", 11)
        try await snooze(rig, "a")
        rig.center.seed("rest_end")
        #expect(await rig.scheduler.pendingCount() == 3)

        rig.scheduler.cancelAll()

        #expect(await rig.scheduler.pendingCount() == 0)
        #expect(rig.center.removeAllCalls == 1)
    }
}

// MARK: - Rest timer

@Suite("NotificationScheduler — rest timer")
struct RestTimerTests {

    @Test("scheduleRestEnd adds one rest_end request at the fire time, with no category or payload")
    func schedules() async throws {
        let rig = Rig()
        try await rig.scheduler.scheduleRestEnd(
            at: at(2026, 3, 10, 8, 1, zone: nil), title: "Rest over", body: "Next set", soundEnabled: true, now: now)
        let request = try #require(rig.center.request("rest_end"))
        #expect(rig.center.identifiers == ["rest_end"])
        #expect(request.title == "Rest over" && request.body == "Next set")
        #expect(request.triggerComponents == components(2026, 3, 10, 8, 1))
        #expect(request.category == "")
        #expect(request.userInfo.isEmpty)
        #expect(request.hasSound)
    }

    @Test("sound follows the flag", arguments: [true, false])
    func sound(enabled: Bool) async throws {
        let rig = Rig()
        try await rig.scheduler.scheduleRestEnd(
            at: at(2026, 3, 10, 8, 1), title: "t", body: "b", soundEnabled: enabled, now: now)
        #expect(rig.center.request("rest_end")?.hasSound == enabled)
    }

    @Test("a new rest replaces the pending one: there is a single slot")
    func singleSlot() async throws {
        let rig = Rig()
        try await rig.scheduler.scheduleRestEnd(
            at: at(2026, 3, 10, 8, 1), title: "first", body: "b", soundEnabled: true, now: now)
        try await rig.scheduler.scheduleRestEnd(
            at: at(2026, 3, 10, 8, 3), title: "second", body: "b", soundEnabled: true, now: now)

        #expect(rig.center.identifiers == ["rest_end"])
        #expect(rig.center.request("rest_end")?.title == "second")
        #expect(rig.center.request("rest_end")?.triggerComponents == components(2026, 3, 10, 8, 3))
    }

    @Test("a fire date that is not after now schedules nothing", arguments: [
        at(2026, 3, 10, 8, 0),      // exactly now
        at(2026, 3, 10, 7, 59),     // earlier
    ])
    func notInTheFuture(fire: Date) async throws {
        let rig = Rig()
        try await rig.scheduler.scheduleRestEnd(at: fire, title: "t", body: "b", soundEnabled: true, now: now)
        #expect(rig.center.requests.isEmpty)
    }

    @Test("a rest that is already over still clears the previous pending rest")
    func staleRestClearsPrevious() async throws {
        let rig = Rig()
        try await rig.scheduler.scheduleRestEnd(
            at: at(2026, 3, 10, 8, 5), title: "old", body: "b", soundEnabled: true, now: now)
        try await rig.scheduler.scheduleRestEnd(
            at: at(2026, 3, 10, 7, 0), title: "new", body: "b", soundEnabled: true, now: now)
        #expect(rig.center.requests.isEmpty)
    }

    @Test("cancelRestEnd removes the rest request and nothing else")
    func cancel() async throws {
        let rig = Rig()
        try await rig.scheduler.scheduleRestEnd(
            at: at(2026, 3, 10, 8, 5), title: "t", body: "b", soundEnabled: true, now: now)
        rig.center.seed("occ_a_2026-03-11")
        rig.scheduler.cancelRestEnd()
        #expect(rig.center.identifiers == ["occ_a_2026-03-11"])
    }

    @Test("a rest_end request is not one the event pipeline owns")
    func notOwnedByEvents() async throws {
        let rig = Rig()
        try await rig.scheduler.scheduleRestEnd(
            at: at(2026, 3, 10, 8, 5), title: "t", body: "b", soundEnabled: true, now: now)
        await rig.scheduler.cancelEventRequests()
        #expect(rig.center.identifiers == ["rest_end"])
    }
}

// MARK: - Snooze

@Suite("NotificationScheduler — snooze")
struct SnoozeTests {

    @Test("a snooze is a delayed request keyed snooze_<eventId>_<unique>, carrying the event's category and payload")
    func snooze() async throws {
        let rig = Rig()
        try await rig.scheduler.scheduleSnooze(
            eventId: "ev1", eventType: .workout, eventTitle: "Push", templateId: "t1",
            delayMinutes: 10, language: .english)

        let request = try #require(rig.center.requests.first)
        #expect(request.identifier.hasPrefix("snooze_ev1_"))
        #expect(UUID(uuidString: String(request.identifier.dropFirst("snooze_ev1_".count))) != nil)
        #expect(request.triggerInterval == 600)
        #expect(request.triggerComponents == nil)
        #expect(request.category == "workout_category")
        #expect(request.userInfo == ["eventId": "ev1", "eventType": "workout", "templateId": "t1", "eventTitle": "Push"])
    }

    @Test("two snoozes of one event are two requests")
    func snoozesAccumulate() async throws {
        let rig = Rig()
        for _ in 0..<2 {
            try await rig.scheduler.scheduleSnooze(
                eventId: "ev1", eventType: .meal, eventTitle: "x", templateId: nil, delayMinutes: 10, language: .english)
        }
        #expect(rig.center.requests.count == 2)
    }

    @Test("the delay is the minutes asked for, never under a minute", arguments: [
        (10, 600.0), (30, 1800.0), (1, 60.0), (0, 60.0), (-5, 60.0),
    ])
    func delay(minutes: Int, seconds: TimeInterval) async throws {
        let rig = Rig()
        try await rig.scheduler.scheduleSnooze(
            eventId: "e", eventType: .meal, eventTitle: "x", templateId: nil, delayMinutes: minutes, language: .english)
        #expect(rig.center.requests.first?.triggerInterval == seconds)
    }

    @Test("sound follows the flag", arguments: [true, false])
    func sound(enabled: Bool) async throws {
        let rig = Rig()
        try await rig.scheduler.scheduleSnooze(
            eventId: "e", eventType: .meal, eventTitle: "x", templateId: nil, delayMinutes: 10,
            soundEnabled: enabled, language: .english)
        #expect(rig.center.requests.first?.hasSound == enabled)
    }
}

// MARK: - Immediate

@Suite("NotificationScheduler — immediate notifications")
struct ImmediateTests {

    @Test("showImmediate adds a request with no trigger and a fresh id")
    func showImmediate() async throws {
        let rig = Rig()
        try await rig.scheduler.showImmediate(title: "Saved", body: "Backup done", type: .meal)
        try await rig.scheduler.showImmediate(title: "Saved", body: "Backup done", type: .meal)

        let requests = rig.center.requests
        #expect(requests.count == 2)                                   // distinct ids: they do not replace each other
        #expect(requests.allSatisfy { UUID(uuidString: $0.identifier) != nil })
        #expect(requests.allSatisfy { $0.isImmediate })
        #expect(requests.first?.title == "Saved" && requests.first?.body == "Backup done")
        #expect(requests.first?.category == "")
    }

    @Test("showImmediate takes a category when given, and sound follows the flag")
    func showImmediateOptions() async throws {
        let rig = Rig()
        try await rig.scheduler.showImmediate(
            title: "t", body: "b", type: .sleep, soundEnabled: false, categoryId: "sleep_stop_category")
        let request = try #require(rig.center.requests.first)
        #expect(request.category == "sleep_stop_category")
        #expect(!request.hasSound)
    }

    @Test("showRestTimerNotification is immediate, under one fixed id, with no category")
    func restTimerNotification() async throws {
        let rig = Rig()
        try await rig.scheduler.showRestTimerNotification(title: "Rest over", body: "Go")
        try await rig.scheduler.showRestTimerNotification(title: "Rest over again", body: "Go", soundEnabled: false)

        #expect(rig.center.identifiers == ["rest_timer"])               // the second replaced the first
        let request = try #require(rig.center.request("rest_timer"))
        #expect(request.isImmediate)
        #expect(request.title == "Rest over again")
        #expect(!request.hasSound)
        #expect(request.category == "")
    }
}

// MARK: - Categories and permission

@Suite("NotificationScheduler — categories and permission")
struct CategoryTests {
    struct Expected: Sendable {
        let category: String
        let actions: [String]
    }

    static let expected = [
        Expected(category: "meal_category", actions: ["meal_approve", "meal_snooze", "meal_remove"]),
        Expected(category: "workout_category", actions: ["workout_start", "workout_done", "workout_snooze", "workout_skip"]),
        Expected(category: "sleep_category", actions: ["sleep_start", "sleep_snooze", "sleep_skip"]),
        Expected(category: "sleep_stop_category", actions: ["sleep_stop"]),
        Expected(category: "weekly_summary_category", actions: []),
    ]

    @Test("registerCategories registers the five categories with their actions", arguments: [AppLanguage.english, .hebrew])
    func categoriesAndActions(language: AppLanguage) {
        let rig = Rig()
        rig.scheduler.registerCategories(language: language)

        let registered = rig.center.categories
        #expect(Set(registered.map(\.identifier)) == Set(Self.expected.map(\.category)))
        for want in Self.expected {
            let category = registered.first { $0.identifier == want.category }
            #expect(category?.actions.map(\.identifier) == want.actions, "\(want.category)")
        }
    }

    @Test("every registered action id is a case of NotificationAction, so the app can route it")
    func actionsAreRoutable() {
        let rig = Rig()
        rig.scheduler.registerCategories()
        let ids = rig.center.categories.flatMap(\.actions).map(\.identifier)
        #expect(!ids.isEmpty)
        for id in ids { #expect(NotificationAction(rawValue: id) != nil, "\(id)") }
    }

    @Test("action titles and the hidden-preview placeholder follow the language", arguments: [
        (AppLanguage.english, "Ate it", "Snooze 10m", "Start Workout", "Stop Sleep", "Wellness reminder"),
        (.hebrew, "אכלתי", "נודניק 10 דק׳", "התחילו אימון", "עצרו שינה", "תזכורת בריאות"),
    ])
    func titles(language: AppLanguage, approve: String, snooze: String, start: String, stop: String, hidden: String) {
        let rig = Rig()
        rig.scheduler.registerCategories(language: language)

        func action(_ id: String) -> UNNotificationAction? { rig.center.categories.flatMap(\.actions).first { $0.identifier == id } }
        #expect(action("meal_approve")?.title == approve)
        #expect(action("meal_snooze")?.title == snooze)
        #expect(action("workout_start")?.title == start)
        #expect(action("sleep_stop")?.title == stop)
        #expect(rig.center.categories.allSatisfy { $0.hiddenPreviewsBodyPlaceholder == hidden })   // SEC-4
    }

    @Test("the destructive meal action is flagged, and the categories report dismissals")
    func optionFlags() {
        let rig = Rig()
        rig.scheduler.registerCategories()
        let meal = rig.center.categories.first { $0.identifier == "meal_category" }
        #expect(meal?.actions.first { $0.identifier == "meal_remove" }?.options.contains(.destructive) == true)
        #expect(meal?.actions.first { $0.identifier == "meal_approve" }?.options.contains(.destructive) == false)
        #expect(rig.center.categories.allSatisfy { $0.options.contains(.customDismissAction) })
        // Everything but "Start workout" runs in the background, so it works from
        // the Apple Watch without opening the iPhone app.
        let foreground = rig.center.categories.flatMap(\.actions)
            .filter { $0.options.contains(.foreground) }.map(\.identifier)
        #expect(foreground == ["workout_start"])
    }

    @Test("requestPermission asks for alert, badge and sound and returns the answer", arguments: [true, false])
    func permission(granted: Bool) async throws {
        let rig = Rig()
        rig.center.authorizationResult = granted
        #expect(try await rig.scheduler.requestPermission() == granted)
        #expect(rig.center.requestedAuthorization == [[.alert, .badge, .sound]])
    }
}
