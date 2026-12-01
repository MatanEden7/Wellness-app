import Foundation
import WellnessModels

/// A local instant in the same calendar production uses (`Calendar.wellnessGregorian`:
/// Gregorian, Sunday-first, the process time zone). `zone` overrides the time zone
/// for tests that must not depend on where they run.
///
/// The one replacement for every private `at` / `local` / `day` helper.
public func at(
    _ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0, zone: TimeZone? = nil
) -> Date {
    var cal = Calendar.wellnessGregorian
    if let zone { cal.timeZone = zone }
    return cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

/// The `yyyyMMdd` integer `Meal.date` is keyed on.
public func dateInt(_ y: Int, _ m: Int, _ d: Int) -> Int {
    y * 10_000 + m * 100 + d
}

public enum TestZones {
    public static let utc = TimeZone(identifier: "UTC")!
    public static let jerusalem = TimeZone(identifier: "Asia/Jerusalem")!
    /// UTC+14: the first zone to reach any given date.
    public static let kiritimati = TimeZone(identifier: "Pacific/Kiritimati")!
    public static let losAngeles = TimeZone(identifier: "America/Los_Angeles")!
}

/// The default "now" for tests that need one but do not care which: noon, 10 March 2026.
public let referenceNow: Date = at(2026, 3, 10, 12)
