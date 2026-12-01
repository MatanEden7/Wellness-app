import Testing
import Foundation
import WellnessModels
import WellnessTestSupport

@Suite("LocalDate")
struct LocalDateTests {
    private func day(_ y: Int, _ m: Int, _ d: Int) -> LocalDate { LocalDate(year: y, month: m, day: d) }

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
