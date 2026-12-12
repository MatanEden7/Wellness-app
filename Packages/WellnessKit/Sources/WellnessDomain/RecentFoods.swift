import Foundation
import WellnessModels

/// A food the user logs often, with the amount they used last time.
public struct RecentFood: Hashable, Sendable {
    public var foodId: String
    /// Stored quantity (the same units as `MealItem.amount`) from the latest log.
    public var lastAmount: Double
    public var count: Int
}

public enum RecentFoods {
    /// The foods logged most often in `meals`, most frequent first, ties broken by
    /// the most recent log, then by id so the order is stable.
    public static func rank(_ meals: [Meal], limit: Int = 8) -> [RecentFood] {
        var stats: [String: (count: Int, lastDate: Int, lastAt: Date, amount: Double)] = [:]
        for meal in meals {
            let at = meal.loggedAt ?? meal.createdAt
            // Quick adds have no food to reopen.
            for item in meal.items where !item.isQuickAdd {
                var s = stats[item.foodId] ?? (0, .min, .distantPast, item.amount)
                s.count += 1
                if (meal.date, at) >= (s.lastDate, s.lastAt) {
                    s.lastDate = meal.date
                    s.lastAt = at
                    s.amount = item.amount
                }
                stats[item.foodId] = s
            }
        }
        return stats
            .sorted {
                if $0.value.count != $1.value.count { return $0.value.count > $1.value.count }
                if $0.value.lastDate != $1.value.lastDate { return $0.value.lastDate > $1.value.lastDate }
                if $0.value.lastAt != $1.value.lastAt { return $0.value.lastAt > $1.value.lastAt }
                return $0.key < $1.key
            }
            .prefix(limit)
            .map { RecentFood(foodId: $0.key, lastAmount: $0.value.amount, count: $0.value.count) }
    }
}
