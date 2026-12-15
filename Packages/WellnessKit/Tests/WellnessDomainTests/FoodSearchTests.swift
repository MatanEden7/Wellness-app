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
        let keys = foods.map { FoodSearch.normalize($0.name) }
        var hits = 0
        var scanned = 0
        let (ratio, search) = TimingBudget.versus({
            hits = typed.reduce(0) { $0 + index.search($1).count }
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

        // Absolute bounds only catch a pathology (measured 2026-12-16: build 66 ms,
        // ~3.6 ms a keystroke); TimingBudget scales them under coverage.
        #expect(build < TimingBudget.budget(.seconds(2)), "index build took \(build)")
        #expect(search / typed.count < TimingBudget.budget(.milliseconds(250)), "\(typed.count) keystrokes took \(search)")
    }

    /// Indexed search must beat a plain scan. Measured 0.33 on 2026-12-16 (debug
    /// build; 4.1 before the byte prefilter and keystroke narrowing): about three
    /// times that is a regression.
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
