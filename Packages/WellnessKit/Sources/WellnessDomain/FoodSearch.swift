import Foundation
import WellnessModels

/// Food-name search over the whole local catalog (starter + ~4,100 Tzameret foods
/// + the user's own), built once per food list and queried on every keystroke.
///
/// Hebrew is matched loosely: niqqud and cantillation are ignored, final letters
/// equal their regular forms (ם = מ), geresh / gershayim / quotes are dropped
/// (צ׳יפס = צ'יפס = ציפס) and doubled י / ו collapse (עגבנייה = עגבניה), so
/// spelling variants find the same food. Latin text is case- and accent-folded.
public enum FoodSearch {
    /// The search key for `text`. `tools/tzameret/build.py` mirrors it (`search_key`).
    public static func normalize(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                                  locale: nil)
        var out = String.UnicodeScalarView()
        var lastWasSpace = true
        for scalar in folded.unicodeScalars {
            let v = scalar.value
            if isHebrewMark(v) || isQuote(v) { continue }
            let mapped: Unicode.Scalar
            switch v {
            case 0x05DA: mapped = "\u{05DB}"   // ך → כ
            case 0x05DD: mapped = "\u{05DE}"   // ם → מ
            case 0x05DF: mapped = "\u{05E0}"   // ן → נ
            case 0x05E3: mapped = "\u{05E4}"   // ף → פ
            case 0x05E5: mapped = "\u{05E6}"   // ץ → צ
            default: mapped = scalar
            }
            if mapped.properties.isAlphabetic || mapped.properties.numericType != nil || mapped == "%" {
                out.append(mapped)
                lastWasSpace = false
            } else if !lastWasSpace {
                out.append(" ")
                lastWasSpace = true
            }
        }
        var key = String(out)
        if key.hasSuffix(" ") { key.removeLast() }
        // Full / defective spelling: a doubled yod or vav is usually one written twice.
        return key.replacingOccurrences(of: "\u{05D9}\u{05D9}", with: "\u{05D9}")
            .replacingOccurrences(of: "\u{05D5}\u{05D5}", with: "\u{05D5}")
    }

    /// Niqqud, cantillation and other combining marks (not maqaf, sof pasuq, etc.).
    private static func isHebrewMark(_ v: UInt32) -> Bool {
        (0x0591...0x05BD).contains(v) || v == 0x05BF || v == 0x05C1 || v == 0x05C2
            || v == 0x05C4 || v == 0x05C5 || v == 0x05C7
    }

    /// Geresh, gershayim and the quote marks people type in their place.
    private static func isQuote(_ v: UInt32) -> Bool {
        v == 0x27 || v == 0x22 || v == 0x60 || v == 0x05F3 || v == 0x05F4
            || (0x2018...0x201F).contains(v)
    }
}

/// A prebuilt index over a food list. Build it when the list changes, not per query.
public struct FoodSearchIndex: Sendable {
    private struct Entry: Sendable {
        let food: FoodItem
        let key: String
        let words: [String]
        /// 0 = the user's own food, 1 = starter food, 2 = Tzameret food.
        let sourceRank: Int
        let order: Int
    }

    private let entries: [Entry]

    /// Every food, own foods first, then starter foods, then the Tzameret catalog
    /// (each group in its original order) — the list shown before anything is typed.
    public let browseOrder: [FoodItem]

    public init(foods: [FoodItem]) {
        var built: [Entry] = []
        built.reserveCapacity(foods.count)
        for (i, food) in foods.enumerated() {
            let key = FoodSearch.normalize(food.name)
            let rank = !food.isStarter ? 0 : (food.id.hasPrefix("tz-") ? 2 : 1)
            built.append(Entry(food: food, key: key,
                               words: key.split(separator: " ").map(String.init),
                               sourceRank: rank, order: i))
        }
        entries = built
        browseOrder = built.sorted { ($0.sourceRank, $0.order) < ($1.sourceRank, $1.order) }.map(\.food)
    }

    public var count: Int { entries.count }

    /// Foods matching `query`, best first: exact name, name starting with the query,
    /// every typed word starting a word of the name (first word first), then a plain
    /// substring match. Ties: own foods, then starter, then Tzameret; shorter names
    /// first. An empty query returns `browseOrder`.
    public func search(_ query: String) -> [FoodItem] {
        let q = FoodSearch.normalize(query)
        guard !q.isEmpty else { return browseOrder }
        let tokens = q.split(separator: " ").map(String.init)
        var hits: [(tier: Int, entry: Entry)] = []
        for entry in entries {
            if let tier = Self.tier(entry, query: q, tokens: tokens) {
                hits.append((tier, entry))
            }
        }
        hits.sort { a, b in
            if a.tier != b.tier { return a.tier < b.tier }
            if a.entry.sourceRank != b.entry.sourceRank { return a.entry.sourceRank < b.entry.sourceRank }
            if a.entry.key.count != b.entry.key.count { return a.entry.key.count < b.entry.key.count }
            return a.entry.order < b.entry.order
        }
        return hits.map(\.entry.food)
    }

    private static func tier(_ e: Entry, query: String, tokens: [String]) -> Int? {
        if e.key == query { return 0 }
        if e.key.hasPrefix(query) { return 1 }
        var allPrefix = true
        for token in tokens where !e.words.contains(where: { $0.hasPrefix(token) }) {
            allPrefix = false
            break
        }
        if allPrefix {
            return e.words.first?.hasPrefix(tokens[0]) == true ? 2 : 3
        }
        if e.key.contains(query) { return 4 }
        if tokens.count > 1, tokens.allSatisfy({ e.key.contains($0) }) { return 5 }
        return nil
    }
}
