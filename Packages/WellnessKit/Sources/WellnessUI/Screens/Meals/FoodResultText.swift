import SwiftUI
import WellnessDomain
import WellnessModels

/// Shared pieces of a food search result (local catalog, recent, online): the name
/// with the typed text highlighted, one "serving · kcal" line, and what VoiceOver says.
enum FoodResultText {
    /// The name with every match of `query` in bold and the accent colour. One
    /// `Text` from one `AttributedString`, so Hebrew, English and numbers keep
    /// their natural (bidi) order — no splitting into separate runs by hand.
    static func highlightedName(_ name: String, query: String) -> AttributedString {
        var attributed = AttributedString(name)
        for range in FoodSearch.highlightRanges(in: name, query: query) {
            guard let r = Range(range, in: attributed) else { continue }
            attributed[r].inlinePresentationIntent = .stronglyEmphasized
            attributed[r].foregroundColor = .accentColor
        }
        return attributed
    }

    /// "100 g · 130 kcal": the reference serving first, then its calories — the
    /// same order for every result.
    static func servingLine(amount: String, kcal: Double) -> String {
        "\(amount) · \(FoodNutritionMath.roundedInt(kcal)) \(String(localized: "kcal", bundle: .module))"
    }

    /// Spoken nutrition for VoiceOver: whole words, never the "g" / "ג" abbreviations.
    /// "130 calories per 100 grams, protein 3 grams, carbs 28 grams, fat 1 gram".
    static func accessibilityValue(
        kind: FoodServingKind, amountLine: String, macros: NutritionMacros, proteinOnly: Bool = false
    ) -> String {
        let per: String = switch kind {
        case .per100g, .perGram: String(localized: "a11yPer100g", bundle: .module)
        case .perMl: String(localized: "a11yPer100ml", bundle: .module)
        case .perOz, .perCount: String(localized: "a11yPerAmount \(amountLine)", bundle: .module)
        }
        let kcal = String(localized: "a11yKcal \(FoodNutritionMath.roundedInt(macros.kcal))", bundle: .module)
        var parts = ["\(kcal) \(per)"]
        let macroList: [(String, Double)] = spokenMacros(macros, proteinOnly: proteinOnly)
        for (name, grams) in macroList {
            parts.append("\(name) \(String(localized: "a11yGrams \(FoodNutritionMath.roundedInt(grams))", bundle: .module))")
        }
        return parts.joined(separator: ", ")
    }

    private static func spokenMacros(_ m: NutritionMacros, proteinOnly: Bool) -> [(String, Double)] {
        let protein = (String(localized: "protein", bundle: .module), m.protein)
        if proteinOnly { return [protein] }
        return [protein,
                (String(localized: "carbs", bundle: .module), m.carbs),
                (String(localized: "fat", bundle: .module), m.fat)]
    }

    /// Calories and the three macros in words, for a total ("650 calories, protein 30 grams, …").
    static func spokenTotals(_ m: NutritionMacros) -> String {
        ([String(localized: "a11yKcal \(FoodNutritionMath.roundedInt(m.kcal))", bundle: .module)]
            + spokenMacros(m, proteinOnly: false).map {
                "\($0.0) \(String(localized: "a11yGrams \(FoodNutritionMath.roundedInt($0.1))", bundle: .module))"
            }).joined(separator: ", ")
    }

    /// A portion in words: grams and millilitres spelled out, other units as shown.
    static func spokenAmount(_ amount: Double, food: FoodItem, unit: String) -> String {
        let whole = FoodNutritionMath.roundedInt(amount)
        switch food.servingKind {
        case .per100g, .perGram: return String(localized: "a11yGrams \(whole)", bundle: .module)
        case .perMl: return String(localized: "a11yMilliliters \(whole)", bundle: .module)
        case .perOz, .perCount: return "\(amount.formatted()) \(unit)"
        }
    }

    /// VoiceOver label: the name, then the brand when there is one.
    static func accessibilityLabel(name: String, brand: String?) -> String {
        [name, brand].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: ", ")
    }
}
