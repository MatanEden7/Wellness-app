import Foundation
import WellnessModels

/// Several foods picked from search to log together ("quick multi-add"): each with
/// its own portion (as the user sees it: grams, ml, pieces), in the order picked.
/// Turned into meal items in one step; nutrition through `FoodNutritionMath`.
public struct FoodMultiPick: Equatable, Sendable {
    public struct Entry: Equatable, Sendable, Identifiable {
        public let food: FoodItem
        /// Displayed quantity (100 = 100 g for a per-100 g food).
        public var amount: Double
        public var id: String { food.id }

        public var macros: NutritionMacros {
            FoodNutritionMath.computeMacrosFromDisplay(food, displayQuantity: amount)
        }
        public var isValid: Bool { amount.isFinite && amount > 0 }
    }

    public private(set) var entries: [Entry] = []

    public init() {}

    public var count: Int { entries.count }
    public var isEmpty: Bool { entries.isEmpty }

    public func contains(_ foodId: String) -> Bool {
        entries.contains { $0.food.id == foodId }
    }

    /// Picks `food` at `amount`, or un-picks it when it is already picked.
    public mutating func toggle(_ food: FoodItem, amount: Double) {
        if let i = entries.firstIndex(where: { $0.food.id == food.id }) {
            entries.remove(at: i)
        } else {
            entries.append(Entry(food: food, amount: amount))
        }
    }

    public mutating func setAmount(_ amount: Double, for foodId: String) {
        guard let i = entries.firstIndex(where: { $0.food.id == foodId }) else { return }
        entries[i].amount = amount
    }

    public mutating func remove(_ foodId: String) {
        entries.removeAll { $0.food.id == foodId }
    }

    /// Something picked and every portion above zero (UI-11: no empty items).
    public var canAdd: Bool { !entries.isEmpty && entries.allSatisfy(\.isValid) }

    /// The picked foods' nutrition together.
    public var totals: NutritionMacros {
        entries.reduce(.zero) { sum, e in
            let m = e.macros
            return NutritionMacros(kcal: sum.kcal + m.kcal, protein: sum.protein + m.protein,
                                   carbs: sum.carbs + m.carbs, fat: sum.fat + m.fat)
        }
    }

    /// One meal item per pick, in pick order; `makeId` names each (injected for tests).
    public func mealItems(mealId: String, makeId: () -> String) -> [MealItem] {
        entries.filter(\.isValid).map { e in
            let stored = FoodNutritionMath.storedQuantity(e.food, displayQuantity: e.amount)
            let m = FoodNutritionMath.computeMacros(e.food, storedQuantity: stored)
            return MealItem(id: makeId(), mealId: mealId, foodId: e.food.id, amount: stored,
                            kcal: m.kcal, protein: m.protein, carbs: m.carbs, fat: m.fat)
        }
    }

    /// The portion a pick starts at: the one used last time (a stored quantity),
    /// else `fallback` (the picker's default, which knows typical serving sizes),
    /// else a sensible default for the food's unit.
    public static func startingAmount(for food: FoodItem, lastStored: Double?, fallback: Double? = nil) -> Double {
        if let lastStored, lastStored.isFinite, lastStored > 0 {
            return FoodNutritionMath.displayQuantity(food, storedQuantity: lastStored)
        }
        return fallback ?? defaultAmount(for: food)
    }

    /// 100 g / 100 g / 250 ml / 4 oz / 1 piece.
    public static func defaultAmount(for food: FoodItem) -> Double {
        switch food.servingKind {
        case .per100g: 100
        case .perGram: 100
        case .perMl: 250
        case .perOz: 4
        case .perCount: 1
        }
    }
}
