import Foundation
import SwiftUI
import Testing
import WellnessDomain
import WellnessModels
@testable import WellnessUI

/// Food search results: highlighted names, the serving line and the VoiceOver phrase.
/// Runs in the test process language; the Hebrew side is checked by the localization audits.
@Suite("Food search results — text")
@MainActor
struct FoodResultTextTests {
    @Test("the highlight marks exactly the matched characters, in one attributed string")
    func highlight() {
        let attributed = FoodResultText.highlightedName("בשר עוף, חזה", query: "עוף")
        #expect(String(attributed.characters) == "בשר עוף, חזה")
        let emphasized = attributed.runs.filter { $0.inlinePresentationIntent == .stronglyEmphasized }
        #expect(emphasized.map { String(attributed[$0.range].characters) } == ["עוף"])
        // No query: nothing emphasized.
        let plain = FoodResultText.highlightedName("Rice", query: "")
        #expect(plain.runs.allSatisfy { $0.inlinePresentationIntent == nil })
    }

    @Test("every result shows the serving first, then its calories")
    func servingLine() {
        let kcal = String(localized: "kcal", bundle: .module)
        #expect(FoodResultText.servingLine(amount: "100 g", kcal: 129.6) == "100 g · 130 \(kcal)")
    }

    @Test("VoiceOver: name and brand as the label; nutrition in whole words as the value")
    func voiceOver() {
        #expect(FoodResultText.accessibilityLabel(name: "חומוס", brand: "צבר") == "חומוס, צבר")
        #expect(FoodResultText.accessibilityLabel(name: "Rice", brand: "") == "Rice")
        let macros = NutritionMacros(kcal: 130, protein: 3, carbs: 28, fat: 1)
        let value = FoodResultText.accessibilityValue(kind: .per100g, amountLine: "100 g", macros: macros)
        let parts = value.components(separatedBy: ", ")
        #expect(parts.count == 4)
        #expect(parts[0] == "\(String(localized: "a11yKcal \(130)", bundle: .module)) \(String(localized: "a11yPer100g", bundle: .module))")
        #expect(parts[1].hasPrefix(String(localized: "protein", bundle: .module)))
        // Never the written abbreviations, which VoiceOver reads as a letter.
        #expect(!value.contains(" g,") && !value.hasSuffix(" g") && !value.contains(" ג"))
        let proteinOnly = FoodResultText.accessibilityValue(kind: .perMl, amountLine: "100 ml", macros: macros, proteinOnly: true)
        #expect(proteinOnly.components(separatedBy: ", ").count == 2)
        #expect(proteinOnly.contains(String(localized: "a11yPer100ml", bundle: .module)))
    }
}
