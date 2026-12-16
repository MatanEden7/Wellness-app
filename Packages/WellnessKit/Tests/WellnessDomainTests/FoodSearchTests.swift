import Foundation
import Testing
import WellnessCatalog
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

@Suite("Food search")
struct FoodSearchTests {
    private func food(_ id: String, _ name: String, starter: Bool = true) -> FoodItem {
        FoodItem(id: id, name: name, unit: "100g", kcalPerUnit: 100, proteinPerUnit: 1,
                 carbsPerUnit: 1, fatPerUnit: 1, isStarter: starter,
                 createdAt: Date(timeIntervalSince1970: 0), updatedAt: Date(timeIntervalSince1970: 0))
    }

    @Test("Hebrew spelling variants share one key: niqqud, final letters, geresh, doubled yod/vav")
    func normalize() {
        #expect(FoodSearch.normalize("שָׁלוֹם") == FoodSearch.normalize("שלומ"))
        #expect(FoodSearch.normalize("צ׳יפס") == "ציפס")
        #expect(FoodSearch.normalize("צ'יפס") == "ציפס")
        #expect(FoodSearch.normalize("עגבנייה") == FoodSearch.normalize("עגבניה"))
        #expect(FoodSearch.normalize("Café  Latte, 3%") == "cafe latte 3%")
        #expect(FoodSearch.normalize("בשר עוף, חזה") == "בשר עופ חזה")
        #expect(FoodSearch.normalize("  ,, ") == "")
    }

    @Test("ranking: exact, then starts-with, then word starts, then contains; own and starter before Tzameret")
    func ranking() {
        let index = FoodSearchIndex(foods: [
            food("tz-1", "בשר עוף, חזה, צלוי"),
            food("tz-2", "עוף, ירך"),
            food("1", "חזה עוף"),
            food("tz-3", "מרק עוף"),
            food("tz-4", "קציצותעוף"),
            food("u1", "עוף של סבתא", starter: false),
            food("tz-5", "עוף"),
            food("tz-6", "אורז"),
        ])
        #expect(index.search("עוף").map(\.id) == ["tz-5", "u1", "tz-2", "1", "tz-3", "tz-1", "tz-4"])
        #expect(index.search("חזה עוף").map(\.id) == ["1", "tz-1"])
        #expect(index.search("עופ").first?.id == "tz-5")   // typed with a regular pe
        #expect(index.search("xyz").isEmpty)
    }

    // MARK: Hebrew search quality — one test per rule

    private var hebrewIndex: FoodSearchIndex {
        FoodSearchIndex(foods: [
            food("1", "כריך טונה"), food("2", "לחם מלא"), food("3", "צ׳יפס"), food("4", "קוטג׳ 5%"),
            food("5", "ביסקוויט, פתי בר"), food("6", "פתי-בר שוקו"), food("7", "פתיבר מיני"),
            food("8", "יוגורט"), food("9", "עגבנייה"), food("10", "חומוס"), food("11", "חומץ"),
            food("12", "חלב"), food("13", "שקשוקה"), food("14", "ש״ח סלט"),
        ])
    }

    @Test("final letters typed either way find the food",
          arguments: [("כריכ", "1"), ("כריך", "1"), ("לחמ", "2"), ("לחם", "2"), ("חומצ", "11"), ("חומץ", "11")])
    func finalLetters(query: String, id: String) {
        #expect(hebrewIndex.search(query).first?.id == id)
    }

    @Test("niqqud and cantillation in the query are ignored")
    func niqqud() {
        #expect(hebrewIndex.search("חָלָב").first?.id == "12")
        #expect(hebrewIndex.search("יֹוגּוּרְט").first?.id == "8")
    }

    @Test("geresh, gershayim and every quote variant match each other and nothing",
          arguments: ["צ׳יפס", "צ'יפס", "צ’יפס", "צ`יפס", "ציפס"])
    func quotes(query: String) {
        #expect(hebrewIndex.search(query).first?.id == "3")
        #expect(hebrewIndex.search("ש\"ח").first?.id == "14")
        #expect(hebrewIndex.search("שח סל").first?.id == "14")
    }

    @Test("spacing and hyphens: joined, spaced and hyphenated spellings find each other")
    func spacing() {
        let index = hebrewIndex
        #expect(Set(index.search("פתיבר").map(\.id)) == ["5", "6", "7"])
        #expect(Set(index.search("פתי בר").map(\.id)) == ["5", "6", "7"])
        #expect(Set(index.search("פתי-בר").map(\.id)) == ["5", "6", "7"])
        #expect(Set(index.search("פתי־בר").map(\.id)) == ["5", "6", "7"])   // maqaf
        // The joined spelling first when typed joined; the spaced ones after it.
        #expect(index.search("פתיבר").first?.id == "7")
        // Under 4 letters a space is not bridged: "בר" alone stays strict.
        #expect(!index.search("יבר").contains { $0.id == "5" })
    }

    @Test("one-letter typos in words of 4+ letters: wrong, missing or extra letter",
          arguments: [("יוגורת", "8"), ("עגבנה", "9"), ("שקשקה", "13"), ("חומוסס", "10"), ("שקשוקח", "13")])
    func typos(query: String, id: String) {
        #expect(hebrewIndex.search(query).first?.id == id)
    }

    @Test("no typo tolerance under 4 letters, and never two typos")
    func typoLimits() {
        let index = hebrewIndex
        #expect(index.search("חלק").isEmpty)        // חלב with one wrong letter, but 3 letters
        #expect(index.search("יוגרת").isEmpty)      // two edits
        #expect(FoodSearchIndex.oneEditPrefix(Array("abcd".unicodeScalars.map(\.value)),
                                              of: Array("abxd".unicodeScalars.map(\.value))))
        #expect(!FoodSearchIndex.oneEditPrefix(Array("abcd".unicodeScalars.map(\.value)),
                                               of: Array("axyd".unicodeScalars.map(\.value))))
    }

    @Test("loose matches rank after every exact, prefix and contains match")
    func looseRanksLast() {
        let index = hebrewIndex
        // חומץ exactly, then חומוס by one wrong letter.
        #expect(index.search("חומץ").map(\.id) == ["11", "10"])
        #expect(index.search("חומוס").map(\.id) == ["10"])     // חומצ is two edits away
        // Typed joined: the joined name first, the spaced ones after it.
        #expect(index.search("פתיבר").map(\.id).first == "7")
    }

    @Test("with enough strict matches no loose ones are added")
    func looseOnlyWhenFew() {
        let many = (0..<FoodSearchIndex.looseThreshold).map { food("s\($0)", "חומוס \($0)") }
        let index = FoodSearchIndex(foods: many + [food("x", "חומץ")])
        #expect(index.search("חומוס").count == FoodSearchIndex.looseThreshold)
    }

    // MARK: Highlighting matches in the original name

    private func marked(_ text: String, _ query: String) -> [String] {
        FoodSearch.highlightRanges(in: text, query: query).map { String(text[$0]) }
    }

    @Test("the whole query is marked where it appears, in the original spelling")
    func highlightWhole() {
        #expect(marked("בשר עוף, חזה", "עוף") == ["עוף"])
        #expect(marked("בשר עוף, חזה", "עופ") == ["עוף"])                 // final letter typed regular
        #expect(marked("Brown rice", "RICE") == ["rice"])
        #expect(marked("Café crème", "cafe") == ["Café"])
        #expect(marked("קוטג׳ 5%", "קוטג 5") == ["קוטג׳ 5"])            // geresh kept inside the mark
        #expect(marked("עגבנייה", "עגבניה") == ["עגבנייה"])               // doubled yod
        #expect(marked("חָלָב", "חלב") == ["חָלָב"])                        // niqqud stays with its letters
    }

    @Test("otherwise each typed word, preferring the start of a word")
    func highlightWords() {
        #expect(marked("בשר עוף, חזה", "חזה עוף") == ["עוף", "חזה"])     // in text order
        #expect(marked("חלב בבקבוק", "בק") == ["בק"])
        #expect(marked("חלב בטעם בננה", "חלב בנ") == ["חלב", "בנ"])      // "בנ" at a word start, not inside
    }

    @Test("nothing is marked for an empty query or a loose (typo) match")
    func highlightNothing() {
        #expect(marked("יוגורט", "") == [])
        #expect(marked("יוגורט", "יוגורת") == [])
    }

    @Test("the character mapping reproduces normalize for every catalog name")
    func mappingMatchesNormalize() {
        let names = Catalog.foods.flatMap { [$0.nameHe, $0.toFoodItem(language: .english).name] } + Catalog.tzameretFoods.map(\.nameHe)
        for name in names {
            let mapped = String(String.UnicodeScalarView(FoodSearch.mappedKey(name).map(\.scalar)))
            #expect(mapped == FoodSearch.normalize(name), "\(name)")
        }
    }

    // MARK: Personal ranking

    @Test("Hebrew: a food the user logs rises above equal matches, never above a better one")
    func personalHebrew() {
        let index = FoodSearchIndex(foods: [
            food("u1", "חומוס ביתי", starter: false), food("tz-1", "חומוס צבר"), food("tz-2", "חומוס"),
            food("tz-3", "סלט חומוס"), food("tz-4", "חומוס אחלה"),
        ])
        // No usage: exact, then prefixes (own first, shorter first), then word match.
        #expect(index.search("חומוס").map(\.id) == ["tz-2", "u1", "tz-1", "tz-4", "tz-3"])
        let usage = FoodUsage(scores: ["tz-4": 3, "tz-1": 1, "tz-3": 9])
        // Logged prefixes first, more used first; the unlogged own food after them.
        // The heavily used word match stays below every prefix match, and the exact name stays first.
        #expect(index.search("חומוס", usage: usage).map(\.id) == ["tz-2", "tz-4", "tz-1", "u1", "tz-3"])
    }

    @Test("English: logged foods first among equal matches, text tiers unchanged")
    func personalEnglish() {
        let index = FoodSearchIndex(foods: [
            food("1", "Rice, white"), food("2", "Rice cakes"), food("3", "Brown rice"), food("4", "Rice"),
        ])
        #expect(index.search("rice").map(\.id) == ["4", "1", "2", "3"])
        // Rice cakes, logged a little, overtakes Rice, white; Brown rice (word match) stays last.
        #expect(index.search("rice", usage: FoodUsage(scores: ["2": 0.2, "3": 5])).map(\.id) == ["4", "2", "1", "3"])
    }

    @Test("a typo or spacing match stays below every strict match however often it was logged")
    func personalNeverLiftsLoose() {
        let index = FoodSearchIndex(foods: [food("1", "יוגורט"), food("2", "יוגורת טבעי")])
        #expect(index.search("יוגורט", usage: FoodUsage(scores: ["2": 50])).map(\.id) == ["1", "2"])
    }

    @Test("empty query: the user's foods by usage first, then the browse order without repeats")
    func personalBrowse() {
        let index = FoodSearchIndex(foods: [food("tz-1", "א"), food("2", "ב"), food("u", "ג", starter: false), food("3", "ד")])
        let usage = FoodUsage(scores: ["3": 1, "tz-1": 2])
        #expect(index.search("", usage: usage).map(\.id) == ["tz-1", "3", "u", "2"])
        #expect(index.search("", usage: .none).map(\.id) == ["u", "2", "3", "tz-1"])
    }

    @Test("an empty query lists own foods, then starter foods, then Tzameret, each in order")
    func browseOrder() {
        let index = FoodSearchIndex(foods: [food("tz-1", "א"), food("2", "ב"), food("u", "ג", starter: false), food("3", "ד")])
        #expect(index.search("").map(\.id) == ["u", "2", "3", "tz-1"])
        #expect(index.search("  ").map(\.id) == index.browseOrder.map(\.id))
        #expect(index.count == 4)
    }

    @Test("no Tzameret food repeats a starter food's name")
    func noStarterDuplicates() {
        let starterKeys = Set(Catalog.foods.map { FoodSearch.normalize($0.nameHe) })
        let clashes = Catalog.tzameretFoods.filter { starterKeys.contains(FoodSearch.normalize($0.nameHe)) }
        #expect(clashes.isEmpty, "\(clashes.map(\.nameHe))")
    }

    @Test("the full catalog (~4,400 foods) indexes and answers keystrokes fast")
    func performance() {
        let foods = Catalog.foods.map { $0.toFoodItem(language: .hebrew) }
            + Catalog.tzameretFoods.map { $0.toFoodItem(language: .hebrew) }
        var index = FoodSearchIndex(foods: [])
        let build = TimingBudget.median(runs: 3) { index = FoodSearchIndex(foods: foods) }
        #expect(index.count == foods.count)
        // Every prefix of a few real searches, as typed.
        let typed = ["עוף", "חזה עוף", "לחם מלא", "שקשוקה", "גבינה לבנה 5", "במבה", "קוטג׳", "יוגורט"]
            .flatMap { word in (1...word.count).map { String(word.prefix($0)) } }
        #expect(index.search("שקשוקה").contains { $0.name.contains("שקשוקה") })

        // The regression signal, immune to load: the same keystrokes as a plain scan of
        // pre-normalised names, timed back to back each round. Whatever slows one slows
        // the other.
        // A heavy user's habits: 200 logged foods, so the personal tie-break is timed too.
        let usage = FoodUsage(scores: Dictionary(uniqueKeysWithValues:
            foods.enumerated().filter { $0.offset % 22 == 0 }.map { ($0.element.id, Double($0.offset % 7) + 0.5) }))
        let keys = foods.map { FoodSearch.normalize($0.name) }
        var hits = 0
        var scanned = 0
        let (ratio, search) = TimingBudget.versus({
            hits = typed.reduce(0) { $0 + index.search($1, usage: usage).count }
        }, baseline: {
            scanned = typed.reduce(0) { total, q in
                let n = FoodSearch.normalize(q)
                return total + keys.filter { $0.contains(n) }.count
            }
        })
        #expect(hits > 0)
        #expect(scanned > 0)
        print("FoodSearch: build \(build), \(typed.count) keystrokes \(search), \(ratio)× a plain scan")
        #expect(ratio < Self.maxScanRatio, "search is \(ratio)× a plain scan")

        // Absolute bounds only catch a pathology (measured 2026-12-16 with the loose
        // tiers: build ~130 ms, ~5.5 ms a keystroke); TimingBudget scales them under coverage.
        #expect(build < TimingBudget.budget(.seconds(2)), "index build took \(build)")
        #expect(search / typed.count < TimingBudget.budget(.milliseconds(250)), "\(typed.count) keystrokes took \(search)")
    }

    /// Indexed search must beat a plain scan. Measured 0.33 on 2026-12-16 (debug
    /// build; 4.1 before the byte prefilter and keystroke narrowing), ~0.5 with the
    /// spacing and typo tiers.
    static let maxScanRatio = 1.0

    @Test("typing narrows from the previous keystroke and finds exactly what a fresh search finds")
    func narrowingMatchesFreshSearch() {
        let foods = Catalog.foods.map { $0.toFoodItem(language: .hebrew) }
            + Catalog.tzameretFoods.map { $0.toFoodItem(language: .hebrew) }
        let typing = FoodSearchIndex(foods: foods)
        // Typed in order (extending, then backspacing, then a new word), each answer
        // against a new index that never saw the earlier keystrokes.
        let sequence = ["ח", "חז", "חזה", "חזה ", "חזה ע", "חזה עו", "חזה ע", "חזה", "גב", "גבינ", "גבינה 5",
                        "עגבנייה", "עגבניה", "צ׳יפס", "ציפס", "x", "לחם מלא", "לחם מ", "מלא"]
        for q in sequence {
            #expect(typing.search(q).map(\.id) == FoodSearchIndex(foods: foods).search(q).map(\.id), "\(q)")
        }
    }
}
