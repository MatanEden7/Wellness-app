import Foundation

/// What the Apple Watch complications show (§25 Watch): calories, water, a running fast
/// and the next workout. The iPhone builds it from the widget snapshot and sends it over
/// WatchConnectivity (application context); the Watch app stores it in its own App
/// Group for its widgets. Foundation only, so the watchOS targets link just this module.
public struct WatchGlance: Codable, Equatable, Sendable {
    public var kcal: Int
    public var kcalGoal: Int
    /// nil = water tracking off.
    public var water: Int?
    public var waterGoal: Int?
    /// nil = no fast running (or fasting off / locked).
    public var fastStartedAt: Date?
    public var fastTargetMinutes: Int?
    public var nextWorkoutTitle: String?
    public var nextWorkoutAt: Date?
    /// When the iPhone built it: counts reset on a new day until the next update.
    public var updatedAt: Date

    public init(
        kcal: Int, kcalGoal: Int, water: Int? = nil, waterGoal: Int? = nil,
        fastStartedAt: Date? = nil, fastTargetMinutes: Int? = nil,
        nextWorkoutTitle: String? = nil, nextWorkoutAt: Date? = nil, updatedAt: Date
    ) {
        self.kcal = kcal; self.kcalGoal = kcalGoal; self.water = water; self.waterGoal = waterGoal
        self.fastStartedAt = fastStartedAt; self.fastTargetMinutes = fastTargetMinutes
        self.nextWorkoutTitle = nextWorkoutTitle; self.nextWorkoutAt = nextWorkoutAt
        self.updatedAt = updatedAt
    }

    /// Field by field, so a glance from an iPhone on another version (the Watch app
    /// updates on its own schedule) still reads: missing numbers are 0 / nil, a missing
    /// `updatedAt` reads as long ago (stale).
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kcal = (try? c.decodeIfPresent(Int.self, forKey: .kcal)) ?? 0
        kcalGoal = (try? c.decodeIfPresent(Int.self, forKey: .kcalGoal)) ?? 0
        water = (try? c.decodeIfPresent(Int.self, forKey: .water)) ?? nil
        waterGoal = (try? c.decodeIfPresent(Int.self, forKey: .waterGoal)) ?? nil
        fastStartedAt = (try? c.decodeIfPresent(Date.self, forKey: .fastStartedAt)) ?? nil
        fastTargetMinutes = (try? c.decodeIfPresent(Int.self, forKey: .fastTargetMinutes)) ?? nil
        nextWorkoutTitle = (try? c.decodeIfPresent(String.self, forKey: .nextWorkoutTitle)) ?? nil
        nextWorkoutAt = (try? c.decodeIfPresent(Date.self, forKey: .nextWorkoutAt)) ?? nil
        updatedAt = (try? c.decodeIfPresent(Date.self, forKey: .updatedAt)) ?? .distantPast
    }

    /// The same 6 hours as the iPhone widgets (`WidgetSnapshot.staleAfter`).
    public static let staleAfter: TimeInterval = 6 * 3600

    public func isStale(at now: Date) -> Bool { now.timeIntervalSince(updatedAt) >= Self.staleAfter }

    public var kcalProgress: Double { kcalGoal > 0 ? min(Double(kcal) / Double(kcalGoal), 1) : 0 }

    public var waterProgress: Double? {
        guard let water, let waterGoal, waterGoal > 0 else { return nil }
        return min(Double(water) / Double(waterGoal), 1)
    }

    public var fastTargetEnd: Date? {
        guard let start = fastStartedAt, let minutes = fastTargetMinutes else { return nil }
        return start.addingTimeInterval(Double(minutes) * 60)
    }

    /// As it reads at `now`: a new day zeroes calories and water; a workout that has
    /// started is no longer "next". The fast keeps running across midnight.
    public func resolved(at now: Date, calendar: Calendar) -> WatchGlance {
        var g = self
        if !calendar.isDate(updatedAt, inSameDayAs: now) {
            g.kcal = 0
            if g.water != nil { g.water = 0 }
        }
        if let at = nextWorkoutAt, at <= now { g.nextWorkoutTitle = nil; g.nextWorkoutAt = nil }
        return g
    }

    /// The moments a complication's timeline needs an entry: midnight and the next
    /// workout's start.
    public func timelineDates(from now: Date, calendar: Calendar) -> [Date] {
        var dates = [now]
        if let midnight = calendar.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0),
                                            matchingPolicy: .nextTime) { dates.append(midnight) }
        if let at = nextWorkoutAt, at > now { dates.append(at) }
        let stale = updatedAt.addingTimeInterval(Self.staleAfter)
        if stale > now { dates.append(stale) }
        return Array(Set(dates)).sorted()
    }

    // MARK: Transport and storage

    /// The application-context key on WatchConnectivity.
    public static let contextKey = "watch_glance"
    /// The Watch app and its widgets share this App Group (on the Watch).
    public static let appGroup = "group.com.matan.wellnessx123"
    static let storeKey = "watch_glance"

    public func encoded() -> Data? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        return try? encoder.encode(self)
    }

    public static func decode(_ data: Data) -> WatchGlance? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(WatchGlance.self, from: data)
    }

    public static func load(defaults: UserDefaults? = UserDefaults(suiteName: appGroup)) -> WatchGlance? {
        defaults?.data(forKey: storeKey).flatMap(decode)
    }

    public func save(defaults: UserDefaults? = UserDefaults(suiteName: WatchGlance.appGroup)) {
        guard let data = encoded() else { return }
        defaults?.set(data, forKey: Self.storeKey)
    }
}
