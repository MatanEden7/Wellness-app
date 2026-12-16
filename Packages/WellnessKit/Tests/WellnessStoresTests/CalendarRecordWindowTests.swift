import Testing
import Foundation
import WellnessModels
import WellnessServices
import WellnessTestSupport
@testable import WellnessStores

/// BR-4: the calendar loads its occurrence records for a window around today, not every
/// record ever, and pages older ones in when they're shown, with the same result.
@Suite("Calendar — record window", .serialized)
struct CalendarRecordWindowTests {
    static let cal = Calendar.wellnessGregorian

    /// A daily event `days` long ending today: every 3rd day done, every 5th skipped.
    @MainActor
    static func history(days: Int) async throws -> StoreHarness {
        let h = try StoreHarness(now: referenceNow)
        let start = cal.date(byAdding: .day, value: -days, to: referenceNow)!
        try await h.data.insertScheduledEvent(Fixture.event(id: "d", scheduledAt: start, recurrence: .daily))
        let today = LocalDate(referenceNow, calendar: cal)
        for n in 1...days {
            let day = today.adding(days: -n, calendar: cal)
            if n % 5 == 0 {
                try await h.data.upsertEventOccurrence(EventOccurrence(eventId: "d", date: day, status: .skipped))
            } else if n % 3 == 0 {
                try await h.data.upsertEventOccurrence(
                    EventOccurrence(eventId: "d", date: day, status: .completed, linkedLogId: "log-\(n)"))
            }
        }
        await h.calendar.load()
        return h
    }

    static func expected(_ n: Int) -> EventStatus? { n % 5 == 0 ? nil : n % 3 == 0 ? .completed : .missed }

    @Test("launch loads only the window: the same rows after 90 days or two years")
    @MainActor func windowIsFlat() async throws {
        let short = try await Self.history(days: 90)
        let long = try await Self.history(days: 730)
        let window = CalendarFeatureStore.windowStart(today: LocalDate(referenceNow, calendar: Self.cal))
        #expect(long.calendar.recordsFrom == window)
        #expect(long.calendar.occurrenceRecords.allSatisfy { $0.date >= window })
        #expect(long.calendar.occurrenceRecords.count == short.calendar.occurrenceRecords.count)
        #expect(try await long.data.allEventOccurrences().count > long.calendar.occurrenceRecords.count * 5)
    }

    @Test("every day of a year shows as before, once its month is opened")
    @MainActor func identical() async throws {
        let h = try await Self.history(days: 365)
        let today = LocalDate(referenceNow, calendar: Self.cal)
        for n in 1...365 {
            let day = today.adding(days: -n, calendar: Self.cal)
            await h.calendar.loadHistory(around: day.startOfDay(calendar: Self.cal))
            await h.calendar.loadRecords(from: day)
            let shown = h.calendar.eventsForDate(day.startOfDay(calendar: Self.cal)).first?.status
            #expect(shown == Self.expected(n), "\(day): \(String(describing: shown))")
        }
    }

    @Test("a read before the window pages the records in by itself")
    @MainActor func pagesOnRead() async throws {
        let h = try await Self.history(days: 365)
        let day = LocalDate(referenceNow, calendar: Self.cal).adding(days: -300, calendar: Self.cal)
        _ = h.calendar.eventsForDate(day.startOfDay(calendar: Self.cal))
        #expect(await eventually { (h.calendar.recordsFrom ?? day) <= day })
        #expect(h.calendar.eventsForDate(day.startOfDay(calendar: Self.cal)).first?.status == Self.expected(300))
    }

    @Test("completing an old day keeps its linked log; a reload keeps what was paged in")
    @MainActor func oldDayWrites() async throws {
        let h = try await Self.history(days: 365)
        let day = LocalDate(referenceNow, calendar: Self.cal).adding(days: -303, calendar: Self.cal)
        try await h.calendar.completeEvent("d", on: day.startOfDay(calendar: Self.cal))
        let record = try await h.data.allEventOccurrences().first { $0.id == EventOccurrence.key(eventId: "d", date: day) }
        #expect(record?.linkedLogId == "log-303")
        #expect((h.calendar.recordsFrom ?? day) <= day)
    }

    @Test("launch time doesn't grow with history: two years loads as fast as 90 days")
    @MainActor func timingIsFlat() async throws {
        let short = try await Self.history(days: 90)
        let long = try await Self.history(days: 730)
        let clock = ContinuousClock()
        var ratios: [Double] = []
        for _ in 0..<5 {
            let l = await clock.measure { await long.calendar.load() }
            let s = await clock.measure { await short.calendar.load() }
            ratios.append(l / s)
        }
        // Measured ~1; loading every record was ~4× here.
        #expect(ratios.sorted()[2] < 2.5)
    }
}
