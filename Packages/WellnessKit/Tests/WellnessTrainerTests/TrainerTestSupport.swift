import Foundation
import Testing
import WellnessModels
import WellnessTestSupport
@testable import WellnessTrainer

// Fixtures shared by the trainer tests.

/// An arbitrary fixed instant for tests that only need offsets from one another.
let t0 = Date(timeIntervalSince1970: 1_700_000_000)
func at(_ seconds: TimeInterval) -> Date { t0.addingTimeInterval(seconds) }

// Fixed clock and zone for every date-dependent test: never the wall clock, and always
// both ends of the day, since time-of-day bugs hide at 08:00 and 23:30.

/// The trainee's zone in every date test.
let tz = TestZones.jerusalem

var civilCal: Calendar {
    var calendar = Calendar.wellnessGregorian
    calendar.timeZone = tz
    return calendar
}

/// A civil date-time in the trainee's zone (midnight unless told otherwise).
func civil(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0) -> Date {
    at(y, m, d, h, mi, zone: tz)
}

/// Wednesday 2026-09-16.
let morning = civil(2026, 9, 16, 8, 0)
let lateNight = civil(2026, 9, 16, 23, 30)

/// "Now" as a test argument, so a failure names the hour it failed at.
struct DayClock: Sendable, CustomTestStringConvertible {
    let label: String
    let now: Date
    var testDescription: String { label }
}

let dayClocks = [DayClock(label: "08:00", now: morning), DayClock(label: "23:30", now: lateNight)]

func sample(_ id: String, now: Date = morning, language: AppLanguage = .hebrew) -> ClientDataset {
    SampleClientData.dataset(for: id, now: now, language: language, timeZone: tz)
}

/// Mid-morning `daysAgo` days before `now`, in the trainee's zone.
func dayAligned(_ daysAgo: Int, from now: Date = morning) -> Date {
    civilCal.date(byAdding: .day, value: -daysAgo, to: civilCal.startOfDay(for: now))!
        .addingTimeInterval(10 * 3600)
}

func ranged(
    _ status: ActivityStatus, daysAgo: Int, id: String,
    kind: ActivityKind = .workout, from now: Date = morning
) -> ClientActivityItem {
    ClientActivityItem(id: id, date: dayAligned(daysAgo, from: now), kind: kind,
                       title: id, status: status)
}

func interval(_ range: ActivityRange, now: Date) -> DateInterval {
    range.interval(now: now, calendar: civilCal)
}
