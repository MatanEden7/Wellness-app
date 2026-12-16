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

    /// Where `query` matches inside `text`, as ranges of the original text (whole
    /// Characters, so niqqud stays with its letter) for highlighting a result. The
    /// whole query is marked where it appears; otherwise each typed word, at the
    /// start of a word when it is there, else its first appearance. Empty when the
    /// text matched only loosely (a typo or spacing), or the query is empty.
    public static func highlightRanges(in text: String, query: String) -> [Range<String.Index>] {
        let q = Array(normalize(query).unicodeScalars)
        guard !q.isEmpty else { return [] }
        let key = mappedKey(text)
        let scalars = key.map(\.scalar)
        // The mapping must reproduce `normalize`; if it ever doesn't, highlight nothing.
        guard String(String.UnicodeScalarView(scalars)) == normalize(text) else { return [] }
        var marked = [Bool](repeating: false, count: scalars.count)
        if let at = firstOccurrence(of: q, in: scalars, wordStart: false) {
            for k in at..<(at + q.count) { marked[k] = true }
        } else {
            for token in q.split(separator: " ").map(Array.init) {
                guard let at = firstOccurrence(of: token, in: scalars, wordStart: true)
                        ?? firstOccurrence(of: token, in: scalars, wordStart: false) else { continue }
                for k in at..<(at + token.count) { marked[k] = true }
            }
        }
        var ranges: [Range<String.Index>] = []
        var k = 0
        while k < marked.count {
            guard marked[k] else { k += 1; continue }
            var end = k
            while end + 1 < marked.count, marked[end + 1] { end += 1 }
            ranges.append(key[k].source.lowerBound..<key[end].source.upperBound)
            k = end + 1
        }
        return ranges
    }

    private static func firstOccurrence(of needle: [Unicode.Scalar], in hay: [Unicode.Scalar], wordStart: Bool) -> Int? {
        guard !needle.isEmpty, needle.count <= hay.count else { return nil }
        for start in 0...(hay.count - needle.count) {
            if wordStart && start > 0 && hay[start - 1] != " " { continue }
            if hay[start..<(start + needle.count)].elementsEqual(needle) { return start }
        }
        return nil
    }

    /// `normalize(text)` scalar by scalar, each with the range of the original
    /// Character it came from. Folds one Character at a time (same result for the
    /// names the app holds; `highlightRanges` checks it).
    static func mappedKey(_ text: String) -> [(scalar: Unicode.Scalar, source: Range<String.Index>)] {
        var out: [(scalar: Unicode.Scalar, source: Range<String.Index>)] = []
        var lastWasSpace = true
        var index = text.startIndex
        while index < text.endIndex {
            let next = text.index(after: index)
            let source = index..<next
            let folded = String(text[source]).folding(
                options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            for scalar in folded.unicodeScalars {
                let v = scalar.value
                if isHebrewMark(v) || isQuote(v) { continue }
                let mapped: Unicode.Scalar
                switch v {
                case 0x05DA: mapped = "\u{05DB}"
                case 0x05DD: mapped = "\u{05DE}"
                case 0x05DF: mapped = "\u{05E0}"
                case 0x05E3: mapped = "\u{05E4}"
                case 0x05E5: mapped = "\u{05E6}"
                default: mapped = scalar
                }
                if mapped.properties.isAlphabetic || mapped.properties.numericType != nil || mapped == "%" {
                    out.append((mapped, source))
                    lastWasSpace = false
                } else if !lastWasSpace {
                    out.append((" ", source))
                    lastWasSpace = true
                }
            }
            index = next
        }
        if out.last?.scalar == " " { out.removeLast() }
        // Doubled yod, then doubled vav, collapse as in `normalize` (left to right).
        for letter in ["\u{05D9}", "\u{05D5}"] as [Unicode.Scalar] {
            var collapsed: [(scalar: Unicode.Scalar, source: Range<String.Index>)] = []
            var k = 0
            while k < out.count {
                if k + 1 < out.count, out[k].scalar == letter, out[k + 1].scalar == letter {
                    collapsed.append((letter, out[k].source.lowerBound..<out[k + 1].source.upperBound))
                    k += 2
                } else {
                    collapsed.append(out[k])
                    k += 1
                }
            }
            out = collapsed
        }
        return out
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
///
/// Speed (per keystroke, ~4,400 foods): every name's key is also kept as UTF-8 bytes,
/// and a food can only match when its key contains every typed word, so one C-level
/// `memmem` per word rejects almost every food before the String-level ranking runs.
/// Typing extends the previous query, and a longer query only ever matches a subset
/// of the shorter one's foods, so each keystroke filters the previous keystroke's
/// candidates instead of the whole catalog. Sort keys (name length) are precomputed.
///
/// Loose matches (ranked after every strict one, and looked for only when the
/// strict tiers find fewer than `looseThreshold` foods, so they never push a real
/// match down): spacing — "פתיבר" finds "פתי בר" / "פתי-בר" (4+ letters) — and one-letter typos
/// (a wrong, missing or extra letter) in typed words of at least `typoMinLength`
/// letters, against the start of a word of the name.
public struct FoodSearchIndex: Sendable {
    /// Strict hits below this and the loose tiers are added after them.
    public static let looseThreshold = 20
    /// Shorter typed words must match exactly: one edit in 2–3 letters is another word.
    public static let typoMinLength = 4

    private struct Entry: Sendable {
        let food: FoodItem
        let key: String
        let words: [String]
        /// `key` in canonical composed UTF-8, for the byte prefilter.
        let bytes: [UInt8]
        /// `bytes` without spaces, for the spacing tier.
        let compact: [UInt8]
        /// Each word's Unicode scalars, for the typo tier.
        let wordScalars: [[UInt32]]
        /// `key.count`, precomputed: counting Characters inside the sort was the hot spot.
        let length: Int
        /// 0 = the user's own food, 1 = starter food, 2 = Tzameret food.
        let sourceRank: Int
        let order: Int
    }

    private let entries: [Entry]
    /// The last query's prefilter survivors (see the type comment).
    private let narrowing = Narrowing()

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
                               bytes: Self.bytes(key), compact: Self.bytes(key).filter { $0 != 0x20 },
                               wordScalars: key.split(separator: " ").map { $0.unicodeScalars.map(\.value) },
                               length: key.count,
                               sourceRank: rank, order: i))
        }
        entries = built
        knownNames = Set(built.map { Self.identity(nameKey: $0.key, brand: $0.food.brand) })
        knownBarcodes = Set(foods.compactMap { $0.barcode.flatMap { $0.isEmpty ? nil : $0 } })
        browseOrder = built.sorted { ($0.sourceRank, $0.order) < ($1.sourceRank, $1.order) }.map(\.food)
    }

    public var count: Int { entries.count }

    /// Name + brand keys and barcodes of every food in the list, so a product found
    /// online can be recognised as one the user already has.
    private let knownNames: Set<String>
    private let knownBarcodes: Set<String>

    private static func identity(nameKey: String, brand: String?) -> String {
        nameKey + "\u{1F}" + FoodSearch.normalize(brand ?? "")
    }

    /// True when the list already holds this product: the same barcode, or the same
    /// name and brand once normalised (a generic catalog food has no brand, so a
    /// branded product of the same name is not a duplicate).
    public func knows(name: String, brand: String?, barcode: String?) -> Bool {
        if let barcode, !barcode.isEmpty, knownBarcodes.contains(barcode) { return true }
        return knownNames.contains(Self.identity(nameKey: FoodSearch.normalize(name), brand: brand))
    }

    /// Foods matching `query`, best first: exact name, name starting with the query,
    /// every typed word starting a word of the name (first word first), then a plain
    /// substring match. Ties: foods the user logged (higher `usage` first), then own
    /// foods, then starter, then Tzameret; shorter names first. Usage never lifts a
    /// food above a better text match. An empty query returns `browseOrder` with the
    /// logged foods first (by usage).
    public func search(_ query: String, usage: FoodUsage = .none) -> [FoodItem] {
        let q = FoodSearch.normalize(query)
        guard !q.isEmpty else { return browse(usage) }
        let tokens = q.split(separator: " ").map(String.init)
        let tokenBytes = tokens.map(Self.bytes)

        // Every tier needs each typed word somewhere in the key: filter on that first.
        let pool = narrowing.candidates(for: q) ?? Array(entries.indices)
        var candidates: [Int] = []
        var hits: [(tier: Int, index: Int)] = []
        for i in pool {
            let entry = entries[i]
            guard Self.containsAll(entry.bytes, tokenBytes) else { continue }
            candidates.append(i)
            if let tier = Self.tier(entry, query: q, tokens: tokens) {
                hits.append((tier, i))
            }
        }
        narrowing.remember(q, candidates)
        if hits.count < Self.looseThreshold {
            hits += looseHits(query: q, tokens: tokens, excluding: Set(hits.map(\.index)))
        }

        // Usage read once per hit, not per comparison.
        var ranked = hits.map { (tier: $0.tier, index: $0.index,
                                 personal: usage.isEmpty ? 0 : usage.score(entries[$0.index].food.id)) }
        ranked.sort { a, b in
            if a.tier != b.tier { return a.tier < b.tier }
            if a.personal != b.personal { return a.personal > b.personal }
            let x = entries[a.index], y = entries[b.index]
            if x.sourceRank != y.sourceRank { return x.sourceRank < y.sourceRank }
            if x.length != y.length { return x.length < y.length }
            return x.order < y.order
        }
        return ranked.map { entries[$0.index].food }
    }

    /// The empty-query list: logged foods by usage, then everything else in browse order.
    private func browse(_ usage: FoodUsage) -> [FoodItem] {
        guard !usage.isEmpty else { return browseOrder }
        let logged = browseOrder.enumerated()
            .filter { usage.score($0.element.id) > 0 }
            .sorted { a, b in
                let sa = usage.score(a.element.id), sb = usage.score(b.element.id)
                return sa != sb ? sa > sb : a.offset < b.offset
            }
            .map(\.element)
        let ids = Set(logged.map(\.id))
        return logged + browseOrder.filter { !ids.contains($0.id) }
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

    /// Spacing (tier 6) and one-letter typos (tier 7) over the whole list: the strict
    /// narrowing doesn't hold for them. Each has a C-level prefilter: the compact
    /// query inside the compact key; for a typo, one half of the typed word appears
    /// exactly (one edit can break only one half).
    private func looseHits(query: String, tokens: [String], excluding strict: Set<Int>) -> [(tier: Int, index: Int)] {
        let compactQuery = Self.bytes(query).filter { $0 != 0x20 }
        let plans = tokens.map(TokenPlan.init)
        let typoPossible = plans.contains { $0.allowsTypo }
        // Spacing needs a few letters: across a space, 2–3 letters match almost anything.
        let spacingPossible = query.unicodeScalars.filter { $0 != " " }.count >= Self.typoMinLength
        var loose: [(tier: Int, index: Int)] = []
        for i in entries.indices where !strict.contains(i) {
            let entry = entries[i]
            if spacingPossible, Self.containsAll(entry.compact, [compactQuery]) {
                loose.append((6, i))
            } else if typoPossible, plans.allSatisfy({ $0.mayMatch(entry.bytes) }),
                      plans.allSatisfy({ $0.matches(entry.wordScalars) }) {
                loose.append((7, i))
            }
        }
        return loose
    }

    /// One typed word for the typo tier.
    private struct TokenPlan {
        let scalars: [UInt32]
        let bytes: [UInt8]
        /// The two halves' bytes (typo-tolerant words only).
        let halves: [[UInt8]]
        var allowsTypo: Bool { !halves.isEmpty }

        init(_ token: String) {
            scalars = token.unicodeScalars.map(\.value)
            bytes = FoodSearchIndex.bytes(token)
            if scalars.count >= FoodSearchIndex.typoMinLength {
                let s = Array(token.unicodeScalars)
                let mid = s.count / 2
                halves = [s[..<mid], s[mid...]].map { part in
                    FoodSearchIndex.bytes(String(String.UnicodeScalarView(part)))
                }
            } else {
                halves = []
            }
        }

        /// Cheap byte check that the word can match at all.
        func mayMatch(_ key: [UInt8]) -> Bool {
            if halves.isEmpty { return FoodSearchIndex.containsAll(key, [bytes]) }
            return halves.contains { FoodSearchIndex.containsAll(key, [$0]) }
        }

        /// Some word starts with this word, exactly or with one edit (typo words only).
        func matches(_ words: [[UInt32]]) -> Bool {
            words.contains { word in
                word.starts(with: scalars) || (allowsTypo && FoodSearchIndex.oneEditPrefix(scalars, of: word))
            }
        }
    }

    /// `typed` is a prefix of `word` after one substitution, deletion or insertion.
    static func oneEditPrefix(_ typed: [UInt32], of word: [UInt32]) -> Bool {
        let n = typed.count
        // A wrong letter: same length prefix, one mismatch.
        if word.count >= n {
            var mismatches = 0
            for k in 0..<n where typed[k] != word[k] {
                mismatches += 1
                if mismatches > 1 { break }
            }
            if mismatches <= 1 { return true }
        }
        // A missing letter: the word's first n+1 letters minus one.
        if word.count >= n + 1, skipsOne(longer: word[0...n], shorter: typed[...]) { return true }
        // An extra letter: the typed word minus one is the word's first n-1 letters.
        if word.count >= n - 1, skipsOne(longer: typed[...], shorter: word[0..<(n - 1)]) { return true }
        return false
    }

    /// `longer` with exactly one element removed equals `shorter` (lengths differ by 1).
    private static func skipsOne(longer: ArraySlice<UInt32>, shorter: ArraySlice<UInt32>) -> Bool {
        guard longer.count == shorter.count + 1 else { return false }
        var i = longer.startIndex, j = shorter.startIndex
        var skipped = false
        while j < shorter.endIndex {
            if longer[i] == shorter[j] {
                i += 1; j += 1
            } else if !skipped {
                skipped = true
                i += 1
            } else {
                return false
            }
        }
        return true
    }

    private static func bytes(_ text: String) -> [UInt8] {
        Array(text.precomposedStringWithCanonicalMapping.utf8)
    }

    /// Each needle occurs in `haystack` (UTF-8 is self-synchronising, so a byte match
    /// of composed text is a match of the same scalars).
    private static func containsAll(_ haystack: [UInt8], _ needles: [[UInt8]]) -> Bool {
        haystack.withUnsafeBytes { h in
            for needle in needles {
                let found = needle.withUnsafeBytes { n in
                    memmem(h.baseAddress, h.count, n.baseAddress, n.count) != nil
                }
                if !found { return false }
            }
            return true
        }
    }

    /// Remembers the last query and the foods that passed its prefilter. A query that
    /// extends it (same normalised text plus more) can only match among those: each
    /// of its words contains a word of the shorter query.
    private final class Narrowing: @unchecked Sendable {
        private let lock = NSLock()
        private var query = ""
        private var survivors: [Int] = []

        func candidates(for q: String) -> [Int]? {
            lock.withLock { !query.isEmpty && q.hasPrefix(query) ? survivors : nil }
        }

        func remember(_ q: String, _ candidates: [Int]) {
            lock.withLock {
                query = q
                survivors = candidates
            }
        }
    }
}
