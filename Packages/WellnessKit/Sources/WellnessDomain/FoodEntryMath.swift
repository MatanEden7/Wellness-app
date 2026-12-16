import Foundation
import WellnessModels

/// Custom-food entry math: label values per serving, and the calories-vs-macros check.
extension FoodNutritionMath {
    /// Kcal per gram of protein and of carbohydrate (Atwater).
    public static let kcalPerGramProteinOrCarbs: Double = 4
    /// Kcal per gram of fat (Atwater).
    public static let kcalPerGramFat: Double = 9
    /// How far the typed calories may be from the macros' calories before the
    /// editor warns: 15 %. Fibre, alcohol and label rounding explain smaller gaps.
    public static let kcalMismatchTolerance: Double = 0.15

    /// Calories the macros account for: 4·protein + 4·carbs + 9·fat.
    public static func macroKcal(protein: Double, carbs: Double, fat: Double) -> Double {
        kcalPerGramProteinOrCarbs * (protein + carbs) + kcalPerGramFat * fat
    }

    /// The macros' calories when the typed calories are more than 15 % away from
    /// them; nil when they agree, or nothing is filled in to compare yet (no macros).
    /// Works the same on per-100 g, per-unit or per-serving values.
    public static func kcalMismatch(kcal: Double, protein: Double, carbs: Double, fat: Double) -> Double? {
        let values = [kcal, protein, carbs, fat]
        guard values.allSatisfy({ $0.isFinite && $0 >= 0 }) else { return nil }
        let expected = macroKcal(protein: protein, carbs: carbs, fat: fat)
        guard expected > 0 else { return nil }
        return abs(kcal - expected) > kcalMismatchTolerance * expected ? expected : nil
    }

    /// A label value given for one serving of `servingGrams`, per 100 g. Nil when
    /// the serving size is missing or not a positive number.
    public static func per100g(fromServing value: Double, servingGrams: Double) -> Double? {
        guard servingGrams.isFinite, servingGrams > 0, value.isFinite else { return nil }
        return value * 100 / servingGrams
    }

    /// A per-100 g value for one serving of `servingGrams` (the other way round).
    public static func perServing(fromPer100g value: Double, servingGrams: Double) -> Double? {
        guard servingGrams.isFinite, servingGrams > 0, value.isFinite else { return nil }
        return value * servingGrams / 100
    }
}

/// "A food with this name is already saved": foods whose name is the same as, or
/// one typo away from, the name being typed for a new food.
public enum FoodDuplicates {
    /// Most similar foods shown.
    public static let limit = 3
    /// Names this long (letters, spaces ignored) or longer may differ by one letter.
    public static let typoMinLength = 4

    /// Foods that look like the same food as `name`/`brand`: the same name once
    /// spelling, spacing, case and niqqud are set aside, or one letter off for
    /// names of 4+ letters. Two different brands are two different products. The
    /// same name first, then the user's own foods, then by name.
    public static func similar(
        toName name: String, brand: String?, in foods: [FoodItem], excluding excludedId: String? = nil
    ) -> [FoodItem] {
        let key = compactKey(name)
        guard !key.isEmpty else { return [] }
        let brandKey = brand.map(compactKey).flatMap { $0.isEmpty ? nil : $0 }
        let typed = Array(key.unicodeScalars)
        var hits: [(food: FoodItem, exact: Bool)] = []
        for food in foods where food.id != excludedId {
            if let brandKey, let other = food.brand.map(compactKey), !other.isEmpty, other != brandKey { continue }
            let other = compactKey(food.name)
            if other == key {
                hits.append((food, true))
            } else if typed.count >= typoMinLength, abs(other.unicodeScalars.count - typed.count) <= 1,
                      withinOneEdit(typed, Array(other.unicodeScalars)) {
                hits.append((food, false))
            }
        }
        return hits.sorted {
            if $0.exact != $1.exact { return $0.exact }
            if $0.food.isStarter != $1.food.isStarter { return !$0.food.isStarter }
            return $0.food.name != $1.food.name ? $0.food.name < $1.food.name : $0.food.id < $1.food.id
        }.prefix(limit).map(\.food)
    }

    /// The search key without spaces, so "חלב סויה" and "חלבסויה" are the same name.
    static func compactKey(_ text: String) -> String {
        FoodSearch.normalize(text).replacingOccurrences(of: " ", with: "")
    }

    /// One substitution, insertion or deletion at most.
    static func withinOneEdit(_ a: [Unicode.Scalar], _ b: [Unicode.Scalar]) -> Bool {
        if a.count == b.count {
            return zip(a, b).filter { $0 != $1 }.count <= 1
        }
        let (long, short) = a.count > b.count ? (a, b) : (b, a)
        guard long.count == short.count + 1 else { return false }
        var i = 0, j = 0, skipped = false
        while i < long.count, j < short.count {
            if long[i] == short[j] { i += 1; j += 1 }
            else if skipped { return false }
            else { skipped = true; i += 1 }
        }
        return true
    }
}
