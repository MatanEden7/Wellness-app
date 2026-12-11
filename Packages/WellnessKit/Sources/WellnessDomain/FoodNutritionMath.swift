import Foundation
import WellnessModels

public enum FoodServingKindParser: Sendable {
    public static func fromLegacyUnit(_ unit: String) -> FoodServingKind {
        let u = unit.lowercased().trimmingCharacters(in: .whitespaces)

        if u == "100g" || u == "100 g" { return .per100g }
        if u == "g" || u == "gram" || u == "grams" { return .perGram }
        if u == "ml" || u == "milliliter" || u == "milliliters" { return .perMl }
        if u == "oz" || u == "ounce" || u == "ounces" { return .perOz }
        if ["piece", "slice", "tbsp", "scoop", "serving", "item", "each"].contains(u) {
            return .perCount
        }
        if u.range(of: #"^\d+g$"#, options: .regularExpression) != nil { return .perCount }
        return .perCount
    }
}

extension FoodItem {
    public var servingKind: FoodServingKind {
        FoodServingKindParser.fromLegacyUnit(unit)
    }
}

public enum FoodNutritionMath: Sendable {
    public static func macroMultiplier(_ kind: FoodServingKind, storedQuantity: Double) -> Double {
        storedQuantity
    }

    public static func displayQuantity(_ food: FoodItem, storedQuantity: Double) -> Double {
        switch food.servingKind {
        case .per100g: storedQuantity * 100
        case .perGram, .perMl, .perOz, .perCount: storedQuantity
        }
    }

    public static func storedQuantity(_ food: FoodItem, displayQuantity: Double) -> Double {
        switch food.servingKind {
        case .per100g: displayQuantity / 100
        case .perGram, .perMl, .perOz, .perCount: displayQuantity
        }
    }

    public static func displayUnitLabel(_ food: FoodItem) -> String {
        switch food.servingKind {
        case .per100g, .perGram: "g"
        case .perMl: "ml"
        case .perOz: "oz"
        case .perCount: food.unit
        }
    }

    public static func computeMacros(_ food: FoodItem, storedQuantity: Double) -> NutritionMacros {
        let m = macroMultiplier(food.servingKind, storedQuantity: storedQuantity)
        return NutritionMacros(
            kcal: food.kcalPerUnit * m,
            protein: food.proteinPerUnit * m,
            carbs: food.carbsPerUnit * m,
            fat: food.fatPerUnit * m
        )
    }

    public static func computeMacrosFromDisplay(
        _ food: FoodItem,
        displayQuantity: Double
    ) -> NutritionMacros {
        computeMacros(food, storedQuantity: storedQuantity(food, displayQuantity: displayQuantity))
    }

    /// `language` localizes the unit token ("g" -> "ג", "slice" -> "פרוסה"); it
    /// defaults to English so existing callers keep their output (UI-4).
    public static func formatAmountLine(
        _ food: FoodItem, storedQuantity: Double, language: AppLanguage = .english
    ) -> String {
        var display = displayQuantity(food, storedQuantity: storedQuantity)
        let rawUnit = displayUnitLabel(food)
        // Weighed amounts read as whole grams / ml ("750 g", not "750.1 g"); small
        // ones keep their decimal ("12.5 g").
        if ["g", "ml"].contains(rawUnit.trimmingCharacters(in: .whitespaces)), display.isFinite, display >= 20 {
            display = display.rounded()
        }
        let unit = localizedUnit(language: language, unit: rawUnit)
        return "\(formatNumber(display)) \(unit)"
    }

    public static func localizedUnit(language: AppLanguage, unit: String) -> String {
        guard language == .hebrew else { return unit }
        let tokens: [String: String] = [
            "g": "ג", "ml": "מ״ל", "oz": "אונקיה",
            "piece": "יחידה", "pieces": "יחידות", "slice": "פרוסה",
            "tbsp": "כף", "tsp": "כפית", "cup": "כוס",
            "scoop": "סקופ", "serving": "מנה", "can": "פחית", "bottle": "בקבוק",
        ]
        let trimmed = unit.trimmingCharacters(in: .whitespaces)
        if let t = tokens[trimmed] { return t }
        if let range = trimmed.range(of: #"^(\d+(?:\.\d+)?)\s*([a-zA-Z]+)$"#, options: .regularExpression) {
            let matched = String(trimmed[range])
            let numEnd = matched.firstIndex(where: { $0.isLetter }) ?? matched.endIndex
            let num = matched[matched.startIndex..<numEnd].trimmingCharacters(in: .whitespaces)
            let alpha = matched[numEnd...].trimmingCharacters(in: .whitespaces).lowercased()
            if let suffix = tokens[alpha] {
                return "\(num) \(suffix)"
            }
        }
        return unit
    }

    private static func formatNumber(_ value: Double) -> String {
        // `Int(value)` traps on NaN, +/-inf and anything beyond Int's range, so a
        // parsed "1e309" must never reach it (DOM-9).
        guard value.isFinite else { return "0" }
        if value.magnitude < 1e15, value == value.rounded(.towardZero) {
            return String(Int(value))
        }
        return String(format: "%.1f", value)
    }

    /// Nearest-integer display for kcal/grams. Rounds (not truncates) so a
    /// per-ml food at 0.6 kcal reads "1", and never traps on non-finite input
    /// (UI-3, UI-9).
    public static func roundedInt(_ value: Double) -> Int {
        guard value.isFinite else { return 0 }
        return Int(max(-1e15, min(1e15, value)).rounded())
    }
}

// MARK: - Displayed totals (UI-9)

/// Macros as shown on screen: each value rounded once to a whole number.
/// A total is the *sum of the rounded rows*, never the rounding of the unrounded
/// sum, so a day total always equals the sum of the rows displayed under it.
public struct DisplayedMacros: Equatable, Sendable {
    public var kcal: Int
    public var protein: Int
    public var carbs: Int
    public var fat: Int

    public static let zero = DisplayedMacros(kcal: 0, protein: 0, carbs: 0, fat: 0)

    public init(kcal: Int, protein: Int, carbs: Int, fat: Int) {
        self.kcal = kcal; self.protein = protein; self.carbs = carbs; self.fat = fat
    }

    /// One row: each value rounded once.
    public init(_ macros: NutritionMacros) {
        self.init(
            kcal: FoodNutritionMath.roundedInt(macros.kcal),
            protein: FoodNutritionMath.roundedInt(macros.protein),
            carbs: FoodNutritionMath.roundedInt(macros.carbs),
            fat: FoodNutritionMath.roundedInt(macros.fat)
        )
    }

    public init(_ item: MealItem) {
        self.init(NutritionMacros(kcal: item.kcal, protein: item.protein, carbs: item.carbs, fat: item.fat))
    }

    /// A meal: the sum of its displayed item rows.
    public init(_ meal: Meal) {
        self = DisplayedMacros.sum(meal.items.map(DisplayedMacros.init(_:)))
    }

    /// A day: the sum of its displayed meal rows.
    public init(meals: [Meal]) {
        self = DisplayedMacros.sum(meals.map(DisplayedMacros.init(_:)))
    }

    public static func sum<S: Sequence>(_ rows: S) -> DisplayedMacros where S.Element == DisplayedMacros {
        rows.reduce(.zero) {
            DisplayedMacros(kcal: $0.kcal + $1.kcal, protein: $0.protein + $1.protein,
                            carbs: $0.carbs + $1.carbs, fat: $0.fat + $1.fat)
        }
    }
}
