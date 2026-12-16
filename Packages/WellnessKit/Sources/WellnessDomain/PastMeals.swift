import Foundation
import WellnessModels

/// When in the day a meal was eaten. Meal names are free text, so "the same meal
/// slot" means the same part of the day — the buckets the meal editor uses to
/// name a new meal (breakfast 5–11, lunch 11–14, snack 14–17, dinner 17–22, late).
public enum MealTimeSlot: String, CaseIterable, Sendable {
    case breakfast, lunch, snack, dinner, late

    public init(hour: Int) {
        switch hour {
        case 5..<11: self = .breakfast
        case 11..<14: self = .lunch
        case 14..<17: self = .snack
        case 17..<22: self = .dinner
        default: self = .late
        }
    }

    /// A meal's slot from when it was logged (else created).
    public static func of(_ meal: Meal, calendar: Calendar = .wellnessGregorian) -> MealTimeSlot {
        MealTimeSlot(hour: calendar.component(.hour, from: meal.loggedAt ?? meal.createdAt))
    }
}

/// "Repeat a past meal": the last days' logged meals, grouped by time-of-day slot.
public enum PastMeals {
    public struct Group: Equatable, Sendable {
        public let slot: MealTimeSlot
        /// Newest first.
        public let meals: [Meal]

        public init(slot: MealTimeSlot, meals: [Meal]) {
            self.slot = slot
            self.meals = meals
        }
    }

    /// Meals with at least one item, minus `excluding` (the meal being filled),
    /// grouped by slot: `preferred` (the slot of the meal being filled) first, then
    /// the day's order. Inside a group, newest first.
    public static func grouped(
        _ meals: [Meal], preferred: MealTimeSlot?, excluding: String?,
        calendar: Calendar = .wellnessGregorian
    ) -> [Group] {
        let usable = meals.filter { !$0.items.isEmpty && $0.id != excluding }
        let byNewest = usable.sorted {
            let a = ($0.date, $0.loggedAt ?? $0.createdAt), b = ($1.date, $1.loggedAt ?? $1.createdAt)
            return a != b ? a > b : $0.id < $1.id
        }
        var order = MealTimeSlot.allCases
        if let preferred { order.removeAll { $0 == preferred }; order.insert(preferred, at: 0) }
        return order.compactMap { slot in
            let inSlot = byNewest.filter { MealTimeSlot.of($0, calendar: calendar) == slot }
            return inSlot.isEmpty ? nil : Group(slot: slot, meals: inSlot)
        }
    }
}
