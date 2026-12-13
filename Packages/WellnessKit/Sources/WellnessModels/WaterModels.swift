import Foundation

/// Water drunk on one day (W3): a count of glasses and the glass size they were
/// logged with. One record per civil day, keyed on the date (`WaterDay.key`), so
/// two devices logging the same day update one row instead of adding two.
public struct WaterDay: Identifiable, Codable, Hashable, Sendable {
    /// The default glass, ml.
    public static let defaultGlassMl = 250
    /// Glass sizes the settings accept, ml.
    public static let glassMlRange: ClosedRange<Int> = 50...1000
    /// The default daily goal, glasses.
    public static let defaultGoalGlasses = 8
    /// Daily goals the settings accept, glasses.
    public static let goalGlassesRange: ClosedRange<Int> = 1...30
    /// The most glasses one day can hold — a cap on a runaway +1, not a health rule.
    public static let maxGlasses = 40

    public var date: LocalDate
    public var glasses: Int
    /// The glass size the day was logged with, ml.
    public var glassMl: Int
    public var updatedAt: Date

    public init(date: LocalDate, glasses: Int, glassMl: Int = WaterDay.defaultGlassMl, updatedAt: Date) {
        self.date = date
        self.glasses = min(max(glasses, 0), Self.maxGlasses)
        self.glassMl = min(max(glassMl, Self.glassMlRange.lowerBound), Self.glassMlRange.upperBound)
        self.updatedAt = updatedAt
    }

    public var id: String { Self.key(date) }

    /// The record key for a day: `water:yyyy-MM-dd`.
    public static func key(_ date: LocalDate) -> String { "water:\(date)" }

    /// Total drunk, ml.
    public var totalMl: Int { glasses * glassMl }
}

extension LocalDate {
    /// From the `yyyymmdd` integer form (`intValue`); nil when it isn't a real date shape.
    public init?(intValue v: Int) {
        let year = v / 10_000, month = (v / 100) % 100, day = v % 100
        guard year > 0, (1...12).contains(month), (1...31).contains(day) else { return nil }
        self.init(year: year, month: month, day: day)
    }
}
