import Foundation
import WellnessModels

/// The defaults that keep logging a food short (docs/LOGGING_SPEED.md): the new
/// meal's slot from the time of day, the food picker opened straight away on a new
/// empty meal, and every food starting at the portion logged last time.
public enum MealLoggingDefaults {
    /// The slot a new meal gets (its default name) at `date`.
    public static func slot(at date: Date, calendar: Calendar = .wellnessGregorian) -> MealTimeSlot {
        MealTimeSlot(hour: calendar.component(.hour, from: date))
    }

    /// A new meal with no foods opens the food picker by itself, once: adding a
    /// food is what the user came for. An existing meal, a meal that already has
    /// foods, or a picker the user already closed, does not.
    public static func opensFoodPicker(isNew: Bool, itemCount: Int, alreadyOpened: Bool) -> Bool {
        isNew && itemCount == 0 && !alreadyOpened
    }

    /// The amount a picked food starts at (display units): the portion logged last
    /// time, else the food's usual amount — the same for search, recent foods,
    /// barcode and multi-add.
    public static func startingAmount(for food: FoodItem, usage: FoodUsage, fallback: Double? = nil) -> Double {
        FoodMultiPick.startingAmount(for: food, lastStored: usage.lastAmounts[food.id], fallback: fallback)
    }
}
