import Foundation
import WellnessModels

/// One of the four values a label photo fills.
public enum NutritionLabelField: String, CaseIterable, Sendable {
    case kcal, protein, carbs, fat
}

/// What a nutrition-label photo said, per 100 g (or 100 ml). Every value is
/// optional: a value the text didn't show, or an implausible one, is nil and the
/// user fills it in. `uncertain` names values read with a guess (an OCR fix, a
/// unit or column that wasn't clear, calories that don't fit the macros): the
/// review screen marks them for checking before they go into the food.
public struct NutritionLabelReading: Equatable, Sendable {
    public var kcal: Double?
    public var protein: Double?
    public var carbs: Double?
    public var fat: Double?
    /// The label said "per 100 ml" (a drink). The editor still stores it per 100 g:
    /// the app has no per-100-ml unit, and for drinks the two are close.
    public var isPer100ml: Bool
    /// Values read with a guess, to be checked.
    public var uncertain: Set<NutritionLabelField>
    /// The label had only a per-serving column: the values were converted from a
    /// serving of this many grams (nil when the size wasn't found — then they are
    /// per serving still, and all uncertain).
    public var servingGrams: Double?
    /// The values came from a per-serving column.
    public var fromServing: Bool

    public init(kcal: Double? = nil, protein: Double? = nil, carbs: Double? = nil,
                fat: Double? = nil, isPer100ml: Bool = false,
                uncertain: Set<NutritionLabelField> = [], servingGrams: Double? = nil,
                fromServing: Bool = false) {
        self.kcal = kcal; self.protein = protein; self.carbs = carbs; self.fat = fat
        self.isPer100ml = isPer100ml
        self.uncertain = uncertain
        self.servingGrams = servingGrams
        self.fromServing = fromServing
    }

    public subscript(field: NutritionLabelField) -> Double? {
        get {
            switch field {
            case .kcal: kcal
            case .protein: protein
            case .carbs: carbs
            case .fat: fat
            }
        }
        set {
            switch field {
            case .kcal: kcal = newValue
            case .protein: protein = newValue
            case .carbs: carbs = newValue
            case .fat: fat = newValue
            }
        }
    }

    /// How many of the four values were read.
    public var foundCount: Int { [kcal, protein, carbs, fat].compactMap { $0 }.count }
    public var isEmpty: Bool { foundCount == 0 }
    /// Values to check: the uncertain ones and the ones not read.
    public var needsCheck: Set<NutritionLabelField> {
        uncertain.union(NutritionLabelField.allCases.filter { self[$0] == nil })
    }
}

/// Reads per-100 g energy and macros out of the text lines of a nutrition-label
/// photo (Q5). Pure: the on-device text recognition hands it lines; nothing here
/// touches Vision, so every label shape is unit-testable.
///
/// Built for Israeli labels ("ערכים תזונתיים ל-100 גרם": "אנרגיה (קלוריות)",
/// "חלבונים (גרם)", "פחמימות (גרם)", "שומנים (גרם)") and English ones.
/// - Columns: the header ("ל-100 גרם | למנה (30 גרם)", "per serving | per 100g")
///   says which number column is per 100 g; with no header the first is. A label
///   with only a per-serving column is converted by its serving size.
/// - Energy: the kcal figure; a kJ-only figure is converted; "1,046" there is a
///   thousand, elsewhere a comma is a decimal point ("8,2").
/// - OCR slips: O/o → 0 and l/I/| → 1 inside numbers, the gram unit ג read as נ
///   ("נרם"), and keywords matched with ג and נ as one letter. A value read
///   through a fix is marked uncertain.
/// - "Of which" rows (sugars, saturated and trans fat, fatty acids) never count
///   as the total.
public enum NutritionLabelParser {
    enum Nutrient: CaseIterable { case energy, protein, carbs, fat }

    struct Read {
        var value: Double
        var uncertain: Bool
    }

    public static func parse(lines rawLines: [String]) -> NutritionLabelReading {
        let lines = rawLines.map(normalize).filter { !$0.isEmpty }
        var reading = NutritionLabelReading()
        reading.isPer100ml = lines.contains { $0.range(of: per100mlPattern, options: .regularExpression) != nil }
        let layout = columnLayout(lines)

        var values: [Nutrient: Read] = [:]
        for (i, line) in lines.enumerated() {
            guard let nutrient = nutrientOrNil(line), values[nutrient] == nil else { continue }
            var read = value(of: nutrient, in: line, column: layout.column)
            if read == nil {
                // The number column came out as its own line under the label.
                for next in lines.dropFirst(i + 1).prefix(2) where nutrientOrNil(next) == nil {
                    let (fixed, _) = fixOCRDigits(stripReferenceAmounts(next))
                    if startsWithNumber(fixed) {
                        read = value(of: nutrient, in: next, column: layout.column)
                        break
                    }
                }
            }
            if let read { values[nutrient] = read }
        }

        var uncertain: Set<NutritionLabelField> = []
        func take(_ nutrient: Nutrient, _ field: NutritionLabelField, limit: Double) -> Double? {
            guard var read = values[nutrient] else { return nil }
            if layout.servingOnly {
                if let grams = layout.servingGrams,
                   let per100 = FoodNutritionMath.per100g(fromServing: read.value, servingGrams: grams) {
                    read.value = per100
                } else {
                    read.uncertain = true
                }
            }
            if layout.ambiguous { read.uncertain = true }
            guard let kept = FoodNutritionMath.plausiblePer100g(read.value, limit: limit) else { return nil }
            if read.uncertain { uncertain.insert(field) }
            return kept
        }
        reading.kcal = take(.energy, .kcal, limit: FoodNutritionMath.maxKcalPer100g)
        reading.protein = take(.protein, .protein, limit: FoodNutritionMath.maxGramsPer100g)
        reading.carbs = take(.carbs, .carbs, limit: FoodNutritionMath.maxGramsPer100g)
        reading.fat = take(.fat, .fat, limit: FoodNutritionMath.maxGramsPer100g)
        // Calories that don't fit the macros: one of them was misread.
        if let kcal = reading.kcal, let p = reading.protein, let c = reading.carbs, let f = reading.fat,
           FoodNutritionMath.kcalMismatch(kcal: kcal, protein: p, carbs: c, fat: f) != nil {
            uncertain.insert(.kcal)
        }
        reading.uncertain = uncertain
        reading.fromServing = layout.servingOnly
        reading.servingGrams = layout.servingOnly ? layout.servingGrams : nil
        return reading
    }

    // MARK: - Columns

    struct ColumnLayout {
        /// Which number on a row is per 100 g (0 = the first).
        var column = 0
        /// Only a per-serving column: values are per serving.
        var servingOnly = false
        var servingGrams: Double?
        /// The header couldn't say which column is which.
        var ambiguous = false
    }

    private static let servingWords = ["למנה", "ליחידה", "לפרוסה", "per serving", "per portion", "serving", "portion"]

    /// Reads the table header: where "per 100 g" and "per serving" sit.
    static func columnLayout(_ lines: [String]) -> ColumnLayout {
        var layout = ColumnLayout()
        let headers = lines.filter { nutrientOrNil($0) == nil }
        var any100 = false
        for line in headers {
            let ref = line.range(of: referencePattern, options: .regularExpression)
            let serving = servingWords.compactMap { line.range(of: $0) }.min { $0.lowerBound < $1.lowerBound }
            if ref != nil { any100 = true }
            if let serving, layout.servingGrams == nil {
                layout.servingGrams = servingSize(in: String(line[serving.upperBound...]))
            }
            if let ref, let serving {
                layout.column = ref.lowerBound < serving.lowerBound ? 0 : 1
                return layout
            }
        }
        if !any100, layout.servingGrams != nil || headers.contains(where: { l in servingWords.contains(where: l.contains) }) {
            layout.servingOnly = true
        }
        return layout
    }

    /// "(30 גרם)", "30g", "30 ג'": the serving size in grams (or ml).
    static func servingSize(in text: String) -> Double? {
        let pattern = "(\\d+(?:[.,]\\d+)?)\\s*(גרם|גר'|גר|ג'|ג|מ\"ל|מל|g|gr|ml)(?![a-zא-ת])"
        guard let range = text.range(of: pattern, options: .regularExpression) else { return nil }
        let found = numbers(in: String(text[range]))
        guard let grams = found.first?.value, grams > 0 else { return nil }
        return grams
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

    /// ג and נ look alike to OCR: keywords match with them as one letter.
    private static func gnFold(_ s: String) -> String { s.replacingOccurrences(of: "ג", with: "נ") }

    static func nutrientOrNil(_ line: String) -> Nutrient? {
        let folded = gnFold(line)
        func has(_ words: [String]) -> Bool { words.contains { folded.contains(gnFold($0)) } }
        if has(subRowWords) { return nil }
        if has(proteinWords) { return .protein }
        if has(carbWords) { return .carbs }
        if fatWords.contains(where: { containsWord(folded, gnFold($0)) }) { return .fat }
        if has(energyWords) { return .energy }
        return nil
    }

    /// "fat" must not match inside another word; Hebrew words match as they are.
    private static func containsWord(_ line: String, _ word: String) -> Bool {
        guard word.first?.isASCII == true else { return line.contains(word) }
        return line.range(of: "\\b\(word)\\b", options: .regularExpression) != nil
    }

    // MARK: - Values

    private static func value(of nutrient: Nutrient, in line: String, column: Int) -> Read? {
        let (body, fixed) = fixOCRDigits(stripReferenceAmounts(stripServingSize(line)))
        if nutrient == .energy {
            guard var read = energyKcal(in: body, column: column) else { return nil }
            read.uncertain = read.uncertain || fixed
            return read
        }
        let found = numbers(in: body)
        guard !found.isEmpty else { return nil }
        let index = min(column, found.count - 1)
        // Asked for the second column but the row has one number: a guess.
        return Read(value: found[index].value, uncertain: fixed || index != column)
    }

    private static let kcalUnits = ["קק\"ל", "קקל", "קילוקלוריות", "קלוריות", "קלוריה", "kcal", "cal"]
    private static let kjUnits = ["קילוג'אול", "קילו ג'אול", "קילוג'ול", "קג'", "קג", "kj"]

    /// The kcal figure of an energy row in `column`: the numbers written with kcal,
    /// else the ones not written with kJ, else kJ figures converted. A figure with
    /// no unit too big for kcal is read as kJ, with a guess.
    private static func energyKcal(in line: String, column: Int) -> Read? {
        let found = numbers(in: line, thousands: true)
        guard !found.isEmpty else { return nil }
        func unitAfter(_ n: NumberMatch) -> String {
            String(line[n.end...].prefix(14)).trimmingCharacters(in: .whitespaces)
        }
        func pick(_ list: [NumberMatch]) -> NumberMatch { list[min(column, list.count - 1)] }
        let isKcal: (NumberMatch) -> Bool = { n in kcalUnits.contains { unitAfter(n).hasPrefix($0) } }
        let isKJ: (NumberMatch) -> Bool = { n in kjUnits.contains { unitAfter(n).hasPrefix($0) } }
        let kcal = found.filter(isKcal)
        if !kcal.isEmpty { return Read(value: pick(kcal).value, uncertain: false) }
        if found.contains(where: isKJ) {
            let plain = found.filter { !isKJ($0) }
            if !plain.isEmpty { return Read(value: pick(plain).value, uncertain: false) }
            return Read(value: FoodNutritionMath.kcal(fromKilojoules: pick(found).value), uncertain: false)
        }
        let mentionsKcal = kcalUnits.contains(where: line.contains) || line.contains("אנרגטי") && !kjUnits.contains(where: line.contains)
        let chosen = pick(found).value
        if !mentionsKcal && kjUnits.contains(where: line.contains) {
            return Read(value: FoodNutritionMath.kcal(fromKilojoules: chosen), uncertain: false)
        }
        if !mentionsKcal, chosen > FoodNutritionMath.maxKcalPer100g {
            let asKcal = FoodNutritionMath.kcal(fromKilojoules: chosen)
            if asKcal <= FoodNutritionMath.maxKcalPer100g { return Read(value: asKcal, uncertain: true) }
        }
        return Read(value: chosen, uncertain: false)
    }

    // MARK: - Numbers

    struct NumberMatch {
        let value: Double
        let offset: Int
        let end: String.Index
    }

    /// Numbers on the line, in order; a "%" (daily value) figure is skipped. A
    /// comma is a decimal point, or with `thousands` (energy) a thousands
    /// separator when three digits follow it ("1,046").
    static func numbers(in line: String, thousands: Bool = false) -> [NumberMatch] {
        guard let regex = try? NSRegularExpression(pattern: "(?<![\\d.,])\\d+(?:[.,]\\d+)?(?!\\s*%)(?![\\d.,])") else { return [] }
        let ns = line as NSString
        return regex.matches(in: line, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            guard let range = Range(m.range, in: line) else { return nil }
            var text = String(line[range])
            if thousands, text.range(of: "^\\d{1,2},\\d{3}$", options: .regularExpression) != nil {
                text = text.replacingOccurrences(of: ",", with: "")
            }
            guard let value = Double(text.replacingOccurrences(of: ",", with: ".")) else { return nil }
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

    /// "(30 גרם)" after "למנה" on a row: the serving size, not a value.
    private static func stripServingSize(_ line: String) -> String {
        line.replacingOccurrences(of: "\\(\\s*\\d+(?:[.,]\\d+)?\\s*(גרם|גר'|גר|ג'|ג|מ\"ל|מל|g|gr|ml)\\s*\\)",
                                  with: " ", options: .regularExpression)
    }

    /// O/o → 0 and l/i/| → 1 inside a token that also has a real digit ("1o.5",
    /// "l2", "O,5" stays a word unless a digit is in it). True when anything changed.
    static func fixOCRDigits(_ line: String) -> (String, Bool) {
        guard let regex = try? NSRegularExpression(pattern: "(?<![a-z])[0-9oil|]+(?:[.,][0-9oil|]+)?(?![a-z])") else {
            return (line, false)
        }
        var out = line
        var changed = false
        let ns = line as NSString
        for m in regex.matches(in: line, range: NSRange(location: 0, length: ns.length)).reversed() {
            let token = ns.substring(with: m.range)
            guard token.contains(where: \.isNumber), token.contains(where: { "oil|".contains($0) }),
                  let range = Range(m.range, in: out) else { continue }
            let fixed = token.map { c -> Character in
                switch c {
                case "o": "0"
                case "i", "l", "|": "1"
                default: c
                }
            }
            out.replaceSubrange(range, with: String(fixed))
            changed = true
        }
        return (out, changed)
    }

    /// Lowercased, quotes unified (״ ׳ ” ’ → " '), the gram unit read as נ put back
    /// ("נרם" → "גרם", "12 נ'" → "12 ג'"), spaces collapsed.
    static func normalize(_ line: String) -> String {
        var s = line.lowercased()
        for (from, to) in [("״", "\""), ("”", "\""), ("“", "\""), ("׳", "'"), ("’", "'"), ("`", "'"), ("\u{200F}", ""), ("\u{200E}", "")] {
            s = s.replacingOccurrences(of: from, with: to)
        }
        s = s.replacingOccurrences(of: "(?<![א-ת])נרם", with: "גרם", options: .regularExpression)
        s = s.replacingOccurrences(of: "(?<=\\d)(\\s*)נ(?='|(?![א-ת]))", with: "$1ג", options: .regularExpression)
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
