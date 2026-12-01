import Testing
import Foundation
import WellnessModels
import WellnessTestSupport

private func day(_ y: Int, _ m: Int, _ d: Int) -> LocalDate { LocalDate(year: y, month: m, day: d) }

// RecurrenceMatcher (CAL-1, CAL-7)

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
