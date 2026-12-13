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
    /// Grams in `count` household measures of `gramsPerMeasure` each ("2 slices of
    /// 30 g" = 60 g). 0 for a non-positive or non-finite count, so it can't log.
    public static func grams(ofMeasures count: Double, gramsPerMeasure: Double) -> Double {
        guard count.isFinite, count > 0, gramsPerMeasure.isFinite, gramsPerMeasure > 0 else { return 0 }
        return count * gramsPerMeasure
    }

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

    // MARK: Quick add (F1)

    /// Highest calories one quick-add item may carry: a typo guard (an extra zero),
    /// well above any real single meal.
    public static let quickAddMaxKcal: Double = 5000
    /// Highest grams of one macro on a quick-add item.
    public static let quickAddMaxGrams: Double = 500
    /// Longest name kept on a quick-add item.
    public static let quickAddNameLimit = 40

    /// A quick-add meal item: the numbers the user typed, no food behind them.
    /// Calories are required (finite, above 0, at most `quickAddMaxKcal`); a missing,
    /// negative or non-finite macro counts as 0, and one above `quickAddMaxGrams`
    /// rejects the item. Values are kept as typed: the display rounds them once,
    /// like every other item. Nil when the input can't be logged.
    public static func quickAddItem(
        id: String, mealId: String, name: String?,
        kcal: Double?, protein: Double? = nil, carbs: Double? = nil, fat: Double? = nil
    ) -> MealItem? {
        guard let kcal, kcal.isFinite, kcal > 0, kcal <= quickAddMaxKcal else { return nil }
        var grams: [Double] = []
        for value in [protein, carbs, fat] {
            guard let value, value.isFinite, value > 0 else { grams.append(0); continue }
            guard value <= quickAddMaxGrams else { return nil }
            grams.append(value)
        }
        let trimmed = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return MealItem(
            id: id, mealId: mealId, foodId: MealItem.quickAddFoodId, amount: 1,
            kcal: kcal, protein: grams[0], carbs: grams[1], fat: grams[2],
            quickName: trimmed.isEmpty ? nil : String(trimmed.prefix(quickAddNameLimit)))
    }

    // MARK: Barcode products (Q2)

    /// Kilocalories in one kilojoule (thermochemical calorie).
    public static let kilojoulesPerKcal = 4.184
    /// Highest plausible kcal per 100 g (pure fat is about 900): above it the
    /// label was almost certainly kilojoules filed as kcal, so the value is dropped.
    public static let maxKcalPer100g: Double = 950
    /// Highest grams of one macro in 100 g.
    public static let maxGramsPer100g: Double = 100

    /// Kcal from kilojoules, for a product that lists only energy in kJ.
    public static func kcal(fromKilojoules kj: Double) -> Double {
        kj / kilojoulesPerKcal
    }

    /// A per-100 g value from a product label kept only when it is plausible:
    /// finite, not negative and at most `limit`. Nil otherwise (the user fills it in).
    public static func plausiblePer100g(_ value: Double?, limit: Double) -> Double? {
        guard let value, value.isFinite, value >= 0, value <= limit else { return nil }
        return value
    }

    /// A per-100 g food from a scanned product's label values (Q2/Q4). A missing
    /// or implausible value becomes 0 for the user to review in the editor.
    public static func per100gFood(
        id: String, name: String, brand: String?, barcode: String?,
        kcal: Double?, protein: Double?, carbs: Double?, fat: Double?,
        now: Date
    ) -> FoodItem {
        FoodItem(
            id: id, name: name, brand: brand, unit: FoodServingUnit.per100g.rawValue,
            kcalPerUnit: plausiblePer100g(kcal, limit: maxKcalPer100g) ?? 0,
            proteinPerUnit: plausiblePer100g(protein, limit: maxGramsPer100g) ?? 0,
            carbsPerUnit: plausiblePer100g(carbs, limit: maxGramsPer100g) ?? 0,
            fatPerUnit: plausiblePer100g(fat, limit: maxGramsPer100g) ?? 0,
            createdAt: now, updatedAt: now, barcode: barcode)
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
