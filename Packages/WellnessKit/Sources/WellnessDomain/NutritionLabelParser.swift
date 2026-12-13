import Foundation
import WellnessModels

/// What a nutrition-label photo said, per 100 g (or 100 ml). Every value is
/// optional: a value the text didn't show, or an implausible one, is nil and the
/// user fills it in the editor.
public struct NutritionLabelReading: Equatable, Sendable {
    public var kcal: Double?
    public var protein: Double?
    public var carbs: Double?
    public var fat: Double?
    /// The label said "per 100 ml" (a drink). The editor still stores it per 100 g:
    /// the app has no per-100-ml unit, and for drinks the two are close.
    public var isPer100ml: Bool

    public init(kcal: Double? = nil, protein: Double? = nil, carbs: Double? = nil,
                fat: Double? = nil, isPer100ml: Bool = false) {
        self.kcal = kcal; self.protein = protein; self.carbs = carbs; self.fat = fat
        self.isPer100ml = isPer100ml
    }

    /// How many of the four values were read.
    public var foundCount: Int { [kcal, protein, carbs, fat].compactMap { $0 }.count }
    public var isEmpty: Bool { foundCount == 0 }
}

/// Reads per-100 g energy and macros out of the text lines of a nutrition-label
/// photo (Q5). Pure: the on-device text recognition hands it lines; nothing here
/// touches Vision, so every label shape is unit-testable.
///
/// Built for Israeli labels ("ערכים תזונתיים ל-100 גרם": "אנרגיה (קלוריות)",
/// "חלבונים (גרם)", "פחמימות (גרם)", "שומנים (גרם)") and English ones. The table's
/// first number column is per 100 g; a per-serving column comes after it, so the
/// first number on a row is taken. "Of which" rows (sugars, saturated and trans
/// fat, fatty acids) never count as the total.
public enum NutritionLabelParser {
    enum Nutrient: CaseIterable { case energy, protein, carbs, fat }

    public static func parse(lines rawLines: [String]) -> NutritionLabelReading {
        let lines = rawLines.map(normalize).filter { !$0.isEmpty }
        var reading = NutritionLabelReading()
        reading.isPer100ml = lines.contains { $0.range(of: per100mlPattern, options: .regularExpression) != nil }

        var values: [Nutrient: Double] = [:]
        for (i, line) in lines.enumerated() {
            guard let nutrient = nutrient(in: line), values[nutrient] == nil else { continue }
            let body = stripReferenceAmounts(line)
            var value = nutrient == .energy ? energyKcal(in: body) : numbers(in: body).first?.value
            if value == nil {
                // The number column came out as its own line under the label.
                for next in lines.dropFirst(i + 1).prefix(2) where nutrientOrNil(next) == nil {
                    let nextBody = stripReferenceAmounts(next)
                    if let first = numbers(in: nextBody).first, first.offset == 0 || startsWithNumber(nextBody) {
                        value = nutrient == .energy ? energyKcal(in: nextBody) : first.value
                        break
                    }
                }
            }
            if let value { values[nutrient] = value }
        }

        reading.kcal = FoodNutritionMath.plausiblePer100g(values[.energy], limit: FoodNutritionMath.maxKcalPer100g)
        reading.protein = FoodNutritionMath.plausiblePer100g(values[.protein], limit: FoodNutritionMath.maxGramsPer100g)
        reading.carbs = FoodNutritionMath.plausiblePer100g(values[.carbs], limit: FoodNutritionMath.maxGramsPer100g)
        reading.fat = FoodNutritionMath.plausiblePer100g(values[.fat], limit: FoodNutritionMath.maxGramsPer100g)
        return reading
    }

    // MARK: - Keywords

    private static let energyWords = ["ערך אנרגטי", "אנרגיה", "קלוריות", "energy", "calories", "kcal"]
    private static let proteinWords = ["חלבונים", "חלבון", "protein"]
    private static let carbWords = ["פחמימות", "פחמימה", "carbohydrate", "carbs"]
    private static let fatWords = ["שומנים", "שומן", "fat"]
    /// Sub-rows of a total ("of which"): never the total itself.
    private static let subRowWords = [
        "מתוכם", "מתוכן", "מתוך", "רווי", "טרנס", "טראנס", "חומצות", "כולסטרול", "סוכרים", "סיבים",
        "of which", "saturated", "trans", "sugars", "fibre", "fiber", "polyols", "fatty",
    ]

    private static func nutrient(in line: String) -> Nutrient? { nutrientOrNil(line) }

    private static func nutrientOrNil(_ line: String) -> Nutrient? {
        if subRowWords.contains(where: line.contains) { return nil }
        if proteinWords.contains(where: line.contains) { return .protein }
        if carbWords.contains(where: line.contains) { return .carbs }
        if fatWords.contains(where: { containsWord(line, $0) }) { return .fat }
        if energyWords.contains(where: line.contains) { return .energy }
        return nil
    }

    /// "fat" must not match inside another word; Hebrew words match as they are.
    private static func containsWord(_ line: String, _ word: String) -> Bool {
        guard word.first?.isASCII == true else { return line.contains(word) }
        return line.range(of: "\\b\(word)\\b", options: .regularExpression) != nil
    }

    // MARK: - Energy

    private static let kcalUnits = ["קק\"ל", "קקל", "קלוריות", "קלוריה", "kcal", "cal"]
    private static let kjUnits = ["קילוג'אול", "קילו ג'אול", "קילוג'ול", "קג'", "קג", "kj"]

    /// The kcal figure of an energy row: the number written with kcal, else the one
    /// not written with kJ, else a lone kJ figure converted.
    private static func energyKcal(in line: String) -> Double? {
        let found = numbers(in: line)
        guard !found.isEmpty else { return nil }
        func unitAfter(_ n: NumberMatch) -> String {
            String(line[n.end...].prefix(14)).trimmingCharacters(in: .whitespaces)
        }
        if let n = found.first(where: { n in kcalUnits.contains { unitAfter(n).hasPrefix($0) } }) {
            return n.value
        }
        let isKJ: (NumberMatch) -> Bool = { n in kjUnits.contains { unitAfter(n).hasPrefix($0) } }
        if let n = found.first(where: { !isKJ($0) }), found.contains(where: isKJ) { return n.value }
        let mentionsKcal = kcalUnits.contains(where: line.contains) || line.contains("אנרגטי") && !kjUnits.contains(where: line.contains)
        if found.allSatisfy(isKJ) || (!mentionsKcal && kjUnits.contains(where: line.contains)) {
            return FoodNutritionMath.kcal(fromKilojoules: found[0].value)
        }
        return found[0].value
    }

    // MARK: - Numbers

    struct NumberMatch {
        let value: Double
        let offset: Int
        let end: String.Index
    }

    /// Numbers on the line, in order; a "%" (daily value) figure is skipped.
    static func numbers(in line: String) -> [NumberMatch] {
        guard let regex = try? NSRegularExpression(pattern: "(?<![\\d.,])\\d+(?:[.,]\\d+)?(?!\\s*%)(?![\\d.,])") else { return [] }
        let ns = line as NSString
        return regex.matches(in: line, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            guard let range = Range(m.range, in: line),
                  let value = Double(line[range].replacingOccurrences(of: ",", with: "."))
            else { return nil }
            return NumberMatch(value: value, offset: m.range.location, end: range.upperBound)
        }
    }

    private static func startsWithNumber(_ line: String) -> Bool {
        line.first?.isNumber == true
    }

    // MARK: - Clean-up

    /// "ל-100 גרם", "100 g", "100 מ\"ל", "per 100ml": the reference amount, not a value.
    private static let referencePattern =
        "(ל\\s*-?\\s*)?(per\\s*)?100\\s*(גרם|גר'|גר|ג'|ג|מ\"ל|מל|מיליליטר|g|gr|ml)(?![a-zא-ת])"
    private static let per100mlPattern = "100\\s*(מ\"ל|מל|מיליליטר|ml)(?![a-zא-ת])"

    private static func stripReferenceAmounts(_ line: String) -> String {
        line.replacingOccurrences(of: referencePattern, with: " ", options: .regularExpression)
    }

    /// Lowercased, quotes unified (״ ׳ ” ’ → " '), spaces collapsed.
    static func normalize(_ line: String) -> String {
        var s = line.lowercased()
        for (from, to) in [("״", "\""), ("”", "\""), ("“", "\""), ("׳", "'"), ("’", "'"), ("`", "'"), ("\u{200F}", ""), ("\u{200E}", "")] {
            s = s.replacingOccurrences(of: from, with: to)
        }
        s = s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespaces)
    }
}

extension FoodNutritionMath {
    /// A new per-100 g food from a label photo (Q5): the read values, 0 where a
    /// value wasn't read, for the user to review in the editor.
    public static func labelFood(
        _ reading: NutritionLabelReading, id: String, name: String, brand: String?,
        barcode: String?, now: Date
    ) -> FoodItem {
        per100gFood(id: id, name: name, brand: brand, barcode: barcode,
                    kcal: reading.kcal, protein: reading.protein,
                    carbs: reading.carbs, fat: reading.fat, now: now)
    }
}
