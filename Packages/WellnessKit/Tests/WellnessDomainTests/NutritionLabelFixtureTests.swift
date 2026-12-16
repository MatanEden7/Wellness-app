import Testing
import Foundation
import WellnessModels
@testable import WellnessDomain

/// Synthetic OCR text of nutrition labels (the lines on-device text recognition
/// returns), Hebrew and English, with what the parser must read from each.
struct LabelFixture: CustomTestStringConvertible, Sendable {
    let name: String
    let lines: [String]
    let kcal: Double?
    let protein: Double?
    let carbs: Double?
    let fat: Double?
    var uncertain: Set<NutritionLabelField> = []
    var per100ml = false
    var fromServing = false
    var servingGrams: Double?

    var testDescription: String { name }

    static let all: [LabelFixture] = [
        LabelFixture(
            name: "Hebrew: per-100 g column first, serving second",
            lines: ["ערכים תזונתיים ל-100 גרם", "ל-100 גרם למנה (30 גרם)",
                    "אנרגיה (קלוריות) 389 117", "חלבונים (גרם) 12.5 3.8", "פחמימות (גרם) 66 19.8",
                    "מתוכן סוכרים (גרם) 21 6.3", "שומנים (גרם) 8,2 2.5"],
            kcal: 389, protein: 12.5, carbs: 66, fat: 8.2),
        LabelFixture(
            name: "Hebrew: serving column first, per-100 g second",
            lines: ["ערכים תזונתיים", "למנה (40 גרם) ל-100 גרם",
                    "אנרגיה (קלוריות) 156 390", "חלבונים (גרם) 2.8 7", "פחמימות (גרם) 30 75", "שומנים (גרם) 2.4 6"],
            kcal: 390, protein: 7, carbs: 75, fat: 6),
        LabelFixture(
            name: "English: per serving | per 100g",
            lines: ["Nutrition Information", "Per serving (25g) Per 100g",
                    "Energy 100 kcal 400 kcal", "Protein 2.5 g 10 g", "Carbohydrate 15 g 60 g",
                    "of which sugars 5 g 20 g", "Fat 3.3 g 13.3 g"],
            kcal: 400, protein: 10, carbs: 60, fat: 13.3),
        LabelFixture(
            name: "Hebrew: only a per-serving column, converted by its size",
            lines: ["ערכים תזונתיים למנה (50 גרם)", "אנרגיה (קלוריות) 200", "חלבונים (גרם) 5",
                    "פחמימות (גרם) 30", "שומנים (גרם) 6.5"],
            kcal: 400, protein: 10, carbs: 60, fat: 13, fromServing: true, servingGrams: 50),
        LabelFixture(
            name: "English: per serving with no size — kept, all to check",
            lines: ["Amount per serving", "Calories 120", "Protein 4g", "Total Carbohydrate 20g", "Total Fat 2g"],
            kcal: 120, protein: 4, carbs: 20, fat: 2,
            uncertain: [.kcal, .protein, .carbs, .fat], fromServing: true),
        LabelFixture(
            name: "Hebrew: kJ and kcal in Hebrew units, thousands comma",
            lines: ["ערכים תזונתיים ל-100 גרם", "ערך אנרגטי 1,046 קילוג׳ול / 250 קק״ל",
                    "חלבונים 9 גרם", "פחמימות 30 גרם", "שומנים 10 גרם"],
            kcal: 250, protein: 9, carbs: 30, fat: 10),
        LabelFixture(
            name: "English: kJ only, with a thousands comma",
            lines: ["per 100g", "Energy (kJ) 1,569", "Protein 6.4 g", "Carbohydrate 46 g", "Fat 17 g"],
            kcal: 1569 / FoodNutritionMath.kilojoulesPerKcal, protein: 6.4, carbs: 46, fat: 17),
        LabelFixture(
            name: "Hebrew: comma decimals everywhere",
            lines: ["ל-100 גרם", "אנרגיה (קלוריות) 52,5", "חלבונים (גרם) 3,3", "פחמימות (גרם) 4,8", "שומנים (גרם) 1,5"],
            kcal: 52.5, protein: 3.3, carbs: 4.8, fat: 1.5),
        LabelFixture(
            name: "OCR: O for 0 and l for 1 inside numbers — read, marked",
            lines: ["Per 100g", "Energy 4O5 kcal", "Protein l2.5 g", "Carbohydrate 6O g", "Fat 17 g"],
            kcal: 405, protein: 12.5, carbs: 60, fat: 17, uncertain: [.kcal, .protein, .carbs]),
        LabelFixture(
            name: "OCR: ג read as נ in units and keywords",
            lines: ["ערכים תזונתיים ל-100 נרם", "אנרגיה (קלוריות) 120", "חלבונים (נרם) 8 נ'",
                    "פחמימות (נרם) 12", "שומנים (נרם) 4,5"],
            kcal: 120, protein: 8, carbs: 12, fat: 4.5),
        LabelFixture(
            name: "OCR: נ read as ג in a keyword",
            lines: ["ל-100 גרם", "חלבוגים (גרם) 21", "שומגים (גרם) 3"],
            kcal: nil, protein: 21, carbs: nil, fat: 3),
        LabelFixture(
            name: "Hebrew drink per 100 ml",
            lines: ["ערכים תזונתיים ל-100 מ״ל", "אנרגיה (קלוריות) 42", "חלבונים (גרם) 0",
                    "פחמימות (גרם) 10.6", "שומנים (גרם) 0"],
            kcal: 42, protein: 0, carbs: 10.6, fat: 0, per100ml: true),
        LabelFixture(
            name: "A kcal figure that doesn't fit the macros is marked",
            lines: ["ל-100 גרם", "אנרגיה (קלוריות) 950", "חלבונים (גרם) 10", "פחמימות (גרם) 20", "שומנים (גרם) 5"],
            kcal: 950, protein: 10, carbs: 20, fat: 5, uncertain: [.kcal]),
        LabelFixture(
            name: "An energy number with no unit too big for kcal is read as kJ, marked",
            lines: ["ל-100 גרם", "אנרגיה 1700", "חלבונים (גרם) 10", "פחמימות (גרם) 60", "שומנים (גרם) 15"],
            kcal: 1700 / FoodNutritionMath.kilojoulesPerKcal, protein: 10, carbs: 60, fat: 15, uncertain: [.kcal]),
        LabelFixture(
            name: "Second column asked for, a row with one number: marked",
            lines: ["למנה (30 גרם) ל-100 גרם", "אנרגיה (קלוריות) 120 400", "חלבונים (גרם) 10",
                    "פחמימות (גרם) 18 60", "שומנים (גרם) 4 13"],
            kcal: 400, protein: 10, carbs: 60, fat: 13, uncertain: [.protein]),
    ]
}

@Suite("Nutrition label parser — synthetic OCR fixtures")
struct NutritionLabelFixtureTests {
    @Test("reads each label as expected", arguments: LabelFixture.all)
    func fixture(_ f: LabelFixture) throws {
        let r = NutritionLabelParser.parse(lines: f.lines)
        func close(_ a: Double?, _ b: Double?) -> Bool {
            switch (a, b) {
            case (nil, nil): true
            case let (x?, y?): abs(x - y) < 0.01
            default: false
            }
        }
        #expect(close(r.kcal, f.kcal), "kcal \(String(describing: r.kcal))")
        #expect(close(r.protein, f.protein), "protein \(String(describing: r.protein))")
        #expect(close(r.carbs, f.carbs), "carbs \(String(describing: r.carbs))")
        #expect(close(r.fat, f.fat), "fat \(String(describing: r.fat))")
        #expect(r.uncertain == f.uncertain)
        #expect(r.isPer100ml == f.per100ml)
        #expect(r.fromServing == f.fromServing)
        #expect(r.servingGrams == f.servingGrams)
    }

    @Test("needs checking: the uncertain values and the ones not read")
    func needsCheck() {
        let r = NutritionLabelReading(kcal: 100, protein: 5, carbs: nil, fat: 2, uncertain: [.protein])
        #expect(r.needsCheck == [.protein, .carbs])
    }

    @Test("OCR digit fixes leave words alone")
    func digitFixes() {
        #expect(NutritionLabelParser.fixOCRDigits("protein l2.5 g") == ("protein 12.5 g", true))
        #expect(NutritionLabelParser.fixOCRDigits("total fat 3 g") == ("total fat 3 g", false))
        #expect(NutritionLabelParser.fixOCRDigits("oil 1o0") == ("oil 100", true))
    }
}
