import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
import WellnessServices
@testable import WellnessStores

@Suite("Online food search in the picker (L10)")
@MainActor
struct OnlineFoodSearchTests {
    private let hummus = OnlineFoodProduct(
        barcode: "7290000066318", name: "חומוס", brand: "צבר",
        kcalPer100g: 281, proteinPer100g: 7.2, carbsPer100g: 11, fatPer100g: 23.5)
    private let partial = OnlineFoodProduct(barcode: "", name: "סלט חומוס", kcalPer100g: 250)

    @Test("nothing goes online until the user starts the search")
    func noSearchBeforeTap() async throws {
        let h = try StoreHarness()
        let search = try #require(h.meals.onlineSearch)
        search.textChanged("חומוס")
        search.textChanged("חומוס צבר")
        await search.settle()
        #expect(search.state == .idle)
        #expect(h.onlineFoodSearch.searches.isEmpty)
    }

    @Test("start searches at once and shows the products")
    func startShowsResults() async throws {
        let h = try StoreHarness()
        h.onlineFoodSearch.results["חומוס"] = [hummus, partial]
        let search = try #require(h.meals.onlineSearch)
        search.start("  חומוס ")
        #expect(search.state == .loading(query: "חומוס"))
        await search.settle()
        #expect(search.state == .results(query: "חומוס", [hummus, partial]))
        #expect(h.onlineFoodSearch.searches == ["חומוס"])
    }

    @Test("no results and offline are their own states")
    func noResultsAndOffline() async throws {
        let h = try StoreHarness()
        let search = try #require(h.meals.onlineSearch)
        search.start("zzzz")
        await search.settle()
        #expect(search.state == .noResults(query: "zzzz"))
        h.onlineFoodSearch.offline = true
        search.start("yyyy")
        await search.settle()
        #expect(search.state == .offline(query: "yyyy"))
    }

    @Test("after start, typing searches again after the pause; the debounce waits on the injected pause")
    func debouncedFollowUp() async throws {
        let gate = AsyncGate()
        let fake = FakeOnlineFoodSearch(results: ["חומוס צבר": [hummus]])
        let paused = PauseRecorder()
        let search = OnlineFoodSearch(searcher: fake, debounce: .milliseconds(450)) { duration in
            await paused.record(duration)
            await gate.wait()
        }
        search.start("חומוס")
        await search.settle()
        search.textChanged("חומוס צבר")
        #expect(search.state == .loading(query: "חומוס צבר"))
        #expect(fake.searches == ["חומוס"])      // still waiting out the pause
        await gate.open()
        await search.settle()
        #expect(fake.searches == ["חומוס", "חומוס צבר"])
        #expect(await paused.durations == [.milliseconds(450)])
        #expect(search.state == .results(query: "חומוס צבר", [hummus]))
    }

    @Test("typing again cancels the search in flight; only the latest answer shows")
    func cancelsInFlight() async throws {
        let gate = AsyncGate()
        let fake = FakeOnlineFoodSearch(results: ["חומוס": [hummus], "טחינה": [partial]])
        fake.gate = gate
        let search = OnlineFoodSearch(searcher: fake, pause: { _ in })
        search.start("חומוס")
        search.textChanged("טחינה")
        await gate.open()
        await search.settle()
        #expect(search.state == .results(query: "טחינה", [partial]))
    }

    @Test("recent queries are cached in memory: the same text (any case/spacing) asks once")
    func caches() async throws {
        let h = try StoreHarness()
        h.onlineFoodSearch.results["Hummus"] = [hummus]
        let search = try #require(h.meals.onlineSearch)
        search.start("Hummus")
        await search.settle()
        search.reset()
        search.start("  hummus ")
        #expect(search.state == .results(query: "hummus", [hummus]))   // at once, from the cache
        await search.settle()
        #expect(h.onlineFoodSearch.searches == ["Hummus"])
    }

    @Test("an offline answer is not cached: trying again asks again")
    func offlineNotCached() async throws {
        let h = try StoreHarness()
        h.onlineFoodSearch.offline = true
        let search = try #require(h.meals.onlineSearch)
        search.start("hummus")
        await search.settle()
        h.onlineFoodSearch.offline = false
        h.onlineFoodSearch.results["hummus"] = [hummus]
        search.start("hummus")
        await search.settle()
        #expect(search.state == .results(query: "hummus", [hummus]))
        #expect(h.onlineFoodSearch.searches.count == 2)
    }

    @Test("the cache keeps only the most recent queries")
    func cacheLimit() async throws {
        let h = try StoreHarness()
        let search = try #require(h.meals.onlineSearch)
        for i in 0...OnlineFoodSearch.cacheLimit {
            search.start("query \(i)")
            await search.settle()
        }
        search.start("query \(OnlineFoodSearch.cacheLimit)")   // newest: cached
        search.start("query 0")                                // oldest: dropped, asks again
        await search.settle()
        #expect(h.onlineFoodSearch.searches.filter { $0 == "query 0" }.count == 2)
        #expect(h.onlineFoodSearch.searches.filter { $0 == "query \(OnlineFoodSearch.cacheLimit)" }.count == 1)
    }

    @Test("clearing the text back to under two letters stops the online search")
    func shortTextResets() async throws {
        let h = try StoreHarness()
        let search = try #require(h.meals.onlineSearch)
        search.start("hummus")
        await search.settle()
        search.textChanged("h")
        #expect(search.state == .idle)
        #expect(OnlineFoodSearch.canSearch("h") == false)
        #expect(OnlineFoodSearch.canSearch("חו"))
    }

    @Test("a picked product becomes an unsaved per-100 g food with its barcode; nothing is saved yet")
    func pickedProductIsDraft() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 9))
        let result = await h.meals.foodForOnlineProduct(hummus)
        guard case .foundOnline(let food) = result else {
            Issue.record("expected foundOnline, got \(result)")
            return
        }
        #expect(food.name == "חומוס")
        #expect(food.barcode == "7290000066318")
        #expect(food.kcalPerUnit == 281)
        #expect(food.unit == FoodServingUnit.per100g.rawValue)
        #expect(food.createdAt == at(2026, 3, 10, 9))
        await h.meals.loadFoods()
        #expect(h.meals.foods.isEmpty)
        // Saved: local from then on, and its barcode scan finds it with no network.
        try await h.meals.insertFood(food)
        #expect(await h.meals.lookUpBarcode("7290000066318") == .foundLocally(food))
        #expect(h.onlineProducts.lookups.isEmpty)
    }

    @Test("a product whose barcode is already one of the user's foods opens that food, no duplicate")
    func pickedProductAlreadySaved() async throws {
        let h = try StoreHarness()
        var own = Fixture.food(id: "mine", name: "My hummus")
        own.barcode = "7290000066318"
        try await h.meals.insertFood(own)
        #expect(await h.meals.foodForOnlineProduct(hummus) == .foundLocally(own))
    }

    @Test("a product without a barcode or values becomes a draft with zeros to fill")
    func partialProduct() async throws {
        let h = try StoreHarness()
        guard case .foundOnline(let food) = await h.meals.foodForOnlineProduct(partial) else {
            Issue.record("expected foundOnline")
            return
        }
        #expect(food.barcode == nil)
        #expect(food.kcalPerUnit == 250)
        #expect(food.proteinPerUnit == 0)
        #expect(!partial.isComplete)
    }
}

@Suite("Online food search — failures and duplicates")
@MainActor
struct OnlineFoodSearchRobustnessTests {
    private let hummus = OnlineFoodProduct(
        barcode: "7290000066318", name: "חומוס", brand: "צבר",
        kcalPer100g: 281, proteinPer100g: 7.2, carbsPer100g: 11, fatPer100g: 23.5)
    private let tahini = OnlineFoodProduct(barcode: "7290000000024", name: "טחינה גולמית", brand: "הנסיך", kcalPer100g: 640)
    private let plainRice = OnlineFoodProduct(barcode: "", name: "Rice, white", brand: nil, kcalPer100g: 130)

    @Test("no answer (timeout / busy / rate limit) is its own state, and is not cached")
    func unavailableNotCached() async throws {
        let h = try StoreHarness()
        h.onlineFoodSearch.unavailable = true
        let search = try #require(h.meals.onlineSearch)
        search.start("hummus")
        await search.settle()
        #expect(search.state == .unavailable(query: "hummus"))
        h.onlineFoodSearch.unavailable = false
        h.onlineFoodSearch.results["hummus"] = [hummus]
        search.start("hummus")                     // "try again"
        await search.settle()
        #expect(search.state == .results(query: "hummus", [hummus]))
        #expect(h.onlineFoodSearch.searches.count == 2)
    }

    @Test("products the user already has are dropped: same barcode, or same name and brand")
    func dedupesAgainstLocalFoods() async throws {
        let h = try StoreHarness()
        var saved = Fixture.food(id: "mine", name: "My hummus")      // saved earlier from a scan
        saved.barcode = "7290000066318"
        try await h.meals.insertFood(saved)
        try await h.meals.insertFood(Fixture.food(id: "tahini", name: "טחינה גולמית", brand: "הנסיך"))
        try await h.meals.insertFood(Fixture.food(id: "rice", name: "Rice  white"))   // spelled differently
        try await h.meals.insertFood(Fixture.food(id: "gen", name: "טחינה"))           // generic, no brand
        let brandedTahini = OnlineFoodProduct(barcode: "", name: "טחינה", brand: "אחוה", kcalPer100g: 650)
        h.onlineFoodSearch.results["חומוס"] = [hummus, tahini, plainRice, brandedTahini]
        let search = try #require(h.meals.onlineSearch)
        search.start("חומוס")
        await search.settle()
        // Only the branded tahini is new: a generic food of the same name is not the same product.
        #expect(search.state == .results(query: "חומוס", [brandedTahini]))
    }

    @Test("when every online product is already saved, the answer reads as nothing new")
    func allKnownIsNoResults() async throws {
        let h = try StoreHarness()
        var saved = Fixture.food(id: "mine", name: "חומוס", brand: "צבר")
        saved.barcode = "7290000066318"
        try await h.meals.insertFood(saved)
        h.onlineFoodSearch.results["חומוס"] = [hummus]
        let search = try #require(h.meals.onlineSearch)
        search.start("חומוס")
        await search.settle()
        #expect(search.state == .noResults(query: "חומוס"))
    }

    @Test("a cached answer is filtered again: a product saved since is no longer offered")
    func cacheRefiltered() async throws {
        let h = try StoreHarness()
        h.onlineFoodSearch.results["חומוס"] = [hummus, tahini]
        let search = try #require(h.meals.onlineSearch)
        search.start("חומוס")
        await search.settle()
        #expect(search.state == .results(query: "חומוס", [hummus, tahini]))
        guard case .foundOnline(let food) = await h.meals.foodForOnlineProduct(hummus) else {
            Issue.record("expected a draft")
            return
        }
        try await h.meals.insertFood(food)        // the user reviewed and saved it
        search.reset()
        search.start("חומוס")                     // from the cache: no new request
        #expect(search.state == .results(query: "חומוס", [tahini]))
        #expect(h.onlineFoodSearch.searches.count == 1)
    }

    @Test("the debounce is long enough that a typed word costs one request")
    func debounceLength() {
        #expect(OnlineFoodSearch.defaultDebounce == .milliseconds(600))
    }
}

/// Records the durations the debounce asked to wait.
private actor PauseRecorder {
    private(set) var durations: [Duration] = []
    func record(_ d: Duration) { durations.append(d) }
}
