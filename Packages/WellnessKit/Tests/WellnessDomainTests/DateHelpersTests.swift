import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

/// `DateHelpers` works in the process time zone (that is what a day means to a user), so
/// every date here is built in it with `at(…)`; nothing depends on which zone that is.
@Suite("DateHelpers")
struct DateHelpersTests {
    @Test("a day starts at local midnight whatever the hour", arguments: [(0, 0), (8, 0), (23, 30)])
    func startOfDayIsMidnight(hour: Int, minute: Int) {
        #expect(DateHelpers.startOfDay(at(2026, 3, 10, hour, minute)) == at(2026, 3, 10, 0, 0))
    }

    @Test("the day number is yyyyMMdd, the same at 08:00 and 23:30", arguments: [(8, 0), (23, 30)])
    func dateToIntIsYYYYMMDD(hour: Int, minute: Int) {
        #expect(DateHelpers.dateToInt(at(2026, 3, 10, hour, minute)) == 20_260_310)
        #expect(DateHelpers.dateToInt(at(2026, 12, 1, hour, minute)) == 20_261_201)
    }

    @Test("a day number converts back to that day's local midnight")
    func intToDateRoundTrips() {
        #expect(DateHelpers.intToDate(20_260_310) == at(2026, 3, 10, 0, 0))
        #expect(DateHelpers.intToDate(20_261_231) == at(2026, 12, 31, 0, 0))
        for day in [20_260_101, 20_260_228, 20_261_105, 20_270_630] {
            #expect(DateHelpers.dateToInt(DateHelpers.intToDate(day)) == day)
        }
    }

    @Test("a week starts on the calendar's first weekday, and every day of it shares that start")
    func startOfWeekIsTheFirstWeekday() {
        // The first weekday comes from the host calendar (Sunday in en_US).
        let firstWeekday = Calendar(identifier: .gregorian).firstWeekday
        let calendar = Calendar.wellnessGregorian
        let start = DateHelpers.startOfWeek(at(2026, 9, 30, 23, 30))
        #expect(calendar.component(.weekday, from: start) == firstWeekday)
        #expect(start == calendar.startOfDay(for: start), "the week starts at midnight")
        #expect(start <= at(2026, 9, 30, 0, 0))
        #expect(calendar.dateComponents([.day], from: start, to: at(2026, 9, 30, 0, 0)).day! < 7)
        for offset in 0..<7 {
            let day = calendar.date(byAdding: .day, value: offset, to: start)!
            #expect(DateHelpers.startOfWeek(day.addingTimeInterval(8 * 3600)) == start, "day \(offset) of the week")
        }
        let nextWeek = calendar.date(byAdding: .day, value: 7, to: start)!
        #expect(DateHelpers.startOfWeek(nextWeek) == nextWeek)
    }

    @Test("a range lists each day it touches, excluding the end")
    func daysInRange() {
        let three = DateHelpers.daysIn(DateRange(at(2026, 9, 28, 0, 0), at(2026, 10, 1, 0, 0)))
        #expect(three == [at(2026, 9, 28, 0, 0), at(2026, 9, 29, 0, 0), at(2026, 9, 30, 0, 0)])
    }

    @Test("a range that starts mid-day still lists that day, and ends before an end that is mid-day")
    func daysInRangeWithTimes() {
        let range = DateRange(at(2026, 9, 28, 23, 30), at(2026, 9, 30, 8, 0))
        #expect(DateHelpers.daysIn(range) == [at(2026, 9, 28, 0, 0), at(2026, 9, 29, 0, 0), at(2026, 9, 30, 0, 0)])
    }

    @Test("an empty range lists no days")
    func daysInEmptyRange() {
        #expect(DateHelpers.daysIn(DateRange(at(2026, 9, 28, 0, 0), at(2026, 9, 28, 0, 0))).isEmpty)
        #expect(DateHelpers.daysIn(DateRange(at(2026, 9, 29, 0, 0), at(2026, 9, 28, 0, 0))).isEmpty)
    }

    @Test("days between counts calendar days, not 24-hour periods")
    func daysBetweenIsCalendarDays() {
        #expect(DateHelpers.daysBetween(at(2026, 9, 28, 23, 30), at(2026, 9, 29, 8, 0)) == 1)
        #expect(DateHelpers.daysBetween(at(2026, 9, 28, 8, 0), at(2026, 9, 28, 23, 30)) == 0)
        #expect(DateHelpers.daysBetween(at(2026, 9, 29, 8, 0), at(2026, 9, 28, 23, 30)) == -1)
        #expect(DateHelpers.daysBetween(at(2026, 9, 25, 12, 0), at(2026, 10, 2, 12, 0)) == 7)
    }
}
