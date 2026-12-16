import Foundation
import WellnessModels

/// How much the user leans on each food: every log adds a weight that halves every
/// `halfLifeDays`, so frequent and recent foods score high and old habits fade.
/// Personal ranking for the food picker: the empty-query list and a tie-break
/// inside each text-match tier of `FoodSearchIndex` (never above a better match).
public struct FoodUsage: Equatable, Sendable {
    public static let halfLifeDays = 14.0
    /// Logs older than this are not read at all.
    public static let windowDays = 90

    public static let none = FoodUsage(scores: [:], lastAmounts: [:])

    /// Decayed log count per food id (> 0 for every logged food).
    public let scores: [String: Double]
    /// Stored quantity from each food's latest log.
    public let lastAmounts: [String: Double]

    public init(scores: [String: Double], lastAmounts: [String: Double] = [:]) {
        self.scores = scores
        self.lastAmounts = lastAmounts
    }

    public var isEmpty: Bool { scores.isEmpty }

    public func score(_ foodId: String) -> Double { scores[foodId] ?? 0 }

    /// Scores from `meals` as of `now` (injected: tests stay deterministic). A log is
    /// aged from when it was eaten: `loggedAt`, else noon of the meal's day (a meal
    /// filed under an earlier day counts as that day). A log "in the future" counts
    /// as now. Quick adds have no food and are skipped.
    public static func from(_ meals: [Meal], now: Date, calendar: Calendar = .wellnessGregorian) -> FoodUsage {
        var scores: [String: Double] = [:]
        var latest: [String: (date: Int, at: Date, amount: Double)] = [:]
        for meal in meals {
            let at = meal.loggedAt ?? noon(of: meal.date, calendar: calendar) ?? meal.createdAt
            let ageDays = max(0, now.timeIntervalSince(at)) / 86_400
            let weight = pow(0.5, ageDays / halfLifeDays)
            for item in meal.items where !item.isQuickAdd {
                scores[item.foodId, default: 0] += weight
                if let l = latest[item.foodId], (l.date, l.at) > (meal.date, at) { continue }
                latest[item.foodId] = (meal.date, at, item.amount)
            }
        }
        return FoodUsage(scores: scores, lastAmounts: latest.mapValues(\.amount))
    }

    private static func noon(of dateInt: Int, calendar: Calendar) -> Date? {
        calendar.date(from: DateComponents(
            year: dateInt / 10_000, month: (dateInt / 100) % 100, day: dateInt % 100, hour: 12))
    }

    /// The top foods, highest score first (ties: id), for the "recent" list.
    public func top(_ limit: Int, among known: Set<String>? = nil) -> [RecentFood] {
        scores
            .filter { known?.contains($0.key) ?? true }
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(limit)
            .map { RecentFood(foodId: $0.key, lastAmount: lastAmounts[$0.key] ?? 0,
                              count: 0) }
    }
}
