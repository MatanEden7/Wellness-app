import Foundation

/// A civil calendar date (year/month/day) with no time or time zone.
///
/// Day-keyed data (per-occurrence completion, exceptions) is keyed on this
/// rather than on a device-local-midnight `Date`, so travelling or a time-zone
/// change never moves which day a record belongs to, and two devices in
/// different zones agree on it (ARC-4 / SYN-B).
public struct LocalDate: Codable, Hashable, Comparable, Sendable, CustomStringConvertible {
    public var year: Int
    public var month: Int
    public var day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year; self.month = month; self.day = day
    }

    /// The civil date `date` falls on in `calendar`'s time zone.
    public init(_ date: Date, calendar: Calendar = .wellnessGregorian) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year ?? 1970, month: c.month ?? 1, day: c.day ?? 1)
    }

    /// Start of this day in `calendar`.
    public func startOfDay(calendar: Calendar = .wellnessGregorian) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? .distantPast
    }

    public func adding(days: Int, calendar: Calendar = .wellnessGregorian) -> LocalDate {
        let d = calendar.date(byAdding: .day, value: days, to: startOfDay(calendar: calendar)) ?? startOfDay(calendar: calendar)
        return LocalDate(d, calendar: calendar)
    }

    /// Calendar weekday, 1 = Sunday … 7 = Saturday.
    public func weekday(calendar: Calendar = .wellnessGregorian) -> Int {
        calendar.component(.weekday, from: startOfDay(calendar: calendar))
    }

    public static func < (a: LocalDate, b: LocalDate) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    /// Stable `yyyy-MM-dd` form, used in record keys and identifiers.
    public var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    /// `yyyymmdd` integer form, matching `Meal.date`.
    public var intValue: Int { year * 10_000 + month * 100 + day }
}

public extension Calendar {
    /// The one calendar convention for recurrence and week math: Gregorian,
    /// weeks start on Sunday (ISSUES #17), current time zone. Built fresh on
    /// each access so a time-zone change is picked up (ARC-4).
    static var wellnessGregorian: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 1
        c.timeZone = .current
        return c
    }
}
