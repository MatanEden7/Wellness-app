import Testing
import Foundation
import WellnessModels
import WellnessDomain
import WellnessTestSupport
@testable import WellnessServices

@Suite("Open Food Facts name search (L10)")
struct OpenFoodFactsSearchTests {
    /// A client with its own roomy budget: the app-wide one is shared across tests.
    private func client(_ http: any HTTPGetting, budget: RequestBudget = RequestBudget(limit: 1_000, window: 60)) -> OpenFoodFactsClient {
        OpenFoodFactsClient(http: http, searchBudget: budget)
    }

    private static func query(_ request: URLRequest) -> [String: String] {
        let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
    }

    private static func isIsraelOnly(_ request: URLRequest) -> Bool {
        query(request)["q"]?.contains("countries:\"en:israel\"") == true
    }

    @Test("only the search text leaves the device: Israel filter, page size, fields; no cookies, generic User-Agent")
    func requestCarriesOnlyTheText() throws {
        let request = try #require(OpenFoodFactsClient.searchRequest(text: "  חומוס  ", israelOnly: true))
        #expect(request.url?.host == "search.openfoodfacts.org")
        #expect(request.url?.path == "/search")
        let q = Self.query(request)
        #expect(q["q"] == "חומוס countries:\"en:israel\"")
        #expect(q["page_size"] == "20")
        #expect(q["fields"] == "code,product_name,product_name_he,product_name_en,brands,nutriments")
        #expect(Set(q.keys) == ["q", "page_size", "fields"])
        #expect(request.value(forHTTPHeaderField: "User-Agent") == "WellnessX-iOS/1.0")
        #expect(request.httpShouldHandleCookies == false)
        #expect(request.timeoutInterval == OpenFoodFactsClient.timeout)
        let world = try #require(OpenFoodFactsClient.searchRequest(text: "hummus", israelOnly: false))
        #expect(Self.query(world)["q"] == "hummus")
    }

    @Test("query syntax is stripped, spaces collapsed, length capped; under two letters is not sent",
          arguments: [
            ("  hummus  ", "hummus"),
            ("hummus\" OR countries:(\"en:france\")", "hummus OR countries en france"),
            ("קוטג' 5%", "קוטג 5%"),
            ("a", nil),
            ("  ", nil),
            ("\"\"", nil),
          ] as [(String, String?)])
    func normalizesText(raw: String, expected: String?) {
        #expect(FoodSearchText.normalized(raw) == expected)
    }

    @Test("a long text is cut at the cap")
    func capsLength() {
        let text = String(repeating: "א", count: 200)
        #expect(FoodSearchText.normalized(text)?.count == FoodSearchText.maxLength)
    }

    @Test("hits parse to products: Hebrew name first, brand tag stripped, kJ converted, no-calorie hits skipped")
    func parsesHits() throws {
        let products = try #require(OpenFoodFactsClient.parseSearch(Data(RecordedOpenFoodFacts.searchHummusIsrael.utf8)))
        #expect(products.map(\.name) == ["חומוס פיקניק", "חומוס", "Hummus kJ"])
        #expect(products[0].brand == "picnic")
        #expect(products[0].barcode == "7290010346004")
        #expect(products[0].isComplete)
        #expect(products[1].brand == "צבר")
        #expect(products[1].kcalPer100g == 281)          // sent as a string
        #expect(products[1].proteinPer100g == nil)
        #expect(!products[1].isComplete)
        #expect(products[2].barcode == "")                // not a barcode: none attached
        #expect(abs((products[2].kcalPer100g ?? 0) - 1046 / 4.184) < 0.001)
        #expect(products[2].food(id: "x", now: referenceNow).barcode == nil)
    }

    @Test("enough Israeli products: one call, Israel only")
    func israelEnough() async {
        let many = #"{"hits":["# + (1...6).map {
            #"{"code":"72900000000\#($0)0","product_name":"חומוס \#($0)","nutriments":{"energy-kcal_100g":200}}"#
        }.joined(separator: ",") + "]}"
        let http = RoutedHTTP { _ in .response(status: 200, body: many) }
        let result = await client(http).search("חומוס")
        guard case .found(let products) = result else {
            Issue.record("expected found, got \(result)")
            return
        }
        #expect(products.count == 6)
        #expect(http.requests.count == 1)
        #expect(http.requests.allSatisfy(Self.isIsraelOnly))
    }

    @Test("few Israeli products: a worldwide call adds more, Israeli first, no duplicates")
    func worldwideFillsIn() async {
        let http = RoutedHTTP { request in
            .response(status: 200, body: Self.isIsraelOnly(request)
                      ? RecordedOpenFoodFacts.searchHummusIsrael : RecordedOpenFoodFacts.searchHummusWorld)
        }
        let result = await client(http).search("hummus")
        guard case .found(let products) = result else {
            Issue.record("expected found, got \(result)")
            return
        }
        #expect(products.map(\.barcode) == ["7290010346004", "7290003727667", "", "0858360005162"])
        #expect(http.requests.count == 2)
    }

    @Test("nothing anywhere is no results")
    func noResults() async {
        let http = RoutedHTTP { _ in .response(status: 200, body: RecordedOpenFoodFacts.searchEmpty) }
        #expect(await client(http).search("zzzz") == .noResults)
    }

    @Test("no connection reads as offline", arguments: [
        URLError.Code.notConnectedToInternet, .networkConnectionLost, .cannotFindHost,
        .cannotConnectToHost, .dnsLookupFailed, .dataNotAllowed,
    ])
    func offline(code: URLError.Code) async {
        let http = RecordedHTTP(.failure(code))
        #expect(await client(http).search("hummus") == .offline)
        #expect(http.requests.count == 1)
    }

    @Test("a timeout, a failing or busy server or a garbled body read as unavailable (try again soon)",
          arguments: [
            RecordedHTTP.Reply.failure(.timedOut),
            .failure(.badServerResponse),
            .response(status: 503, body: "busy"),
            .response(status: 500, body: "{}"),
            .response(status: 200, body: "<html>"),
            .rateLimited(retryAfter: nil),
          ])
    func unavailable(reply: RecordedHTTP.Reply) async {
        let http = RecordedHTTP(reply)
        #expect(await client(http).search("hummus") == .unavailable)
        #expect(http.requests.count == 1)
    }

    // MARK: Rate limit and User-Agent rules

    @Test("the search budget caps requests per minute; over it nothing is sent")
    func budgetCapsRequests() async {
        let clock = TestClock(referenceNow)
        let budget = RequestBudget(limit: 3, window: 60, now: clock.read)
        // Few Israeli results: each search uses two requests (Israel + worldwide).
        let http = RoutedHTTP { _ in .response(status: 200, body: RecordedOpenFoodFacts.searchHummusIsrael) }
        let c = client(http, budget: budget)
        guard case .found = await c.search("hummus") else { Issue.record("first search"); return }
        #expect(http.requests.count == 2)
        // One request left: the Israeli call goes, the worldwide fill-in is skipped.
        guard case .found(let products) = await c.search("tahini") else { Issue.record("second search"); return }
        #expect(products.count == 3)
        #expect(http.requests.count == 3)
        // Budget spent: nothing goes out until the window has passed.
        #expect(await c.search("pita") == .unavailable)
        #expect(http.requests.count == 3)
        clock.advance(by: 61)
        guard case .found = await c.search("pita") else { Issue.record("after the window"); return }
        #expect(http.requests.count == 5)
    }

    @Test("a 429 closes the budget for Retry-After seconds, then searching resumes")
    func tooManyRequestsBacksOff() async {
        let clock = TestClock(referenceNow)
        let budget = RequestBudget(limit: 100, window: 60, now: clock.read)
        let limited = LockedFlag(true)
        let http = RoutedHTTP { _ in
            limited.value ? .rateLimited(retryAfter: "30")
                : .response(status: 200, body: RecordedOpenFoodFacts.searchHummusIsrael)
        }
        let c = client(http, budget: budget)
        #expect(await c.search("hummus") == .unavailable)
        limited.value = false
        clock.advance(by: 20)
        #expect(await c.search("hummus") == .unavailable)    // still backing off: nothing sent
        #expect(http.requests.count == 1)
        #expect(await budget.available == 0)
        clock.advance(by: 11)
        guard case .found = await c.search("hummus") else { Issue.record("after Retry-After"); return }
    }

    @Test("a sliding window: old requests free up room one by one")
    func slidingWindow() async {
        let clock = TestClock(referenceNow)
        let budget = RequestBudget(limit: 2, window: 60, now: clock.read)
        #expect(await budget.take())
        clock.advance(by: 30)
        #expect(await budget.take())
        #expect(await budget.take() == false)
        clock.advance(by: 31)                       // the first is now 61 s old
        #expect(await budget.available == 1)
        #expect(await budget.take())
        #expect(await budget.take() == false)
    }

    @Test("the app's shared budget is Open Food Facts' published search limit: 10 a minute")
    func sharedBudget() {
        #expect(RequestBudget.openFoodFactsSearch.limit == 10)
        #expect(RequestBudget.openFoodFactsSearch.window == 60)
    }

    @Test("only the generic app name and Accept go as headers: no personal data, cookies, language or location")
    func headersAreGeneric() throws {
        let request = try #require(OpenFoodFactsClient.searchRequest(text: "חומוס", israelOnly: true))
        #expect(request.allHTTPHeaderFields == ["User-Agent": "WellnessX-iOS/1.0", "Accept": "application/json"])
        #expect(!OpenFoodFactsClient.userAgent.contains("@"))
        #expect(request.httpShouldHandleCookies == false)
        #expect(request.httpBody == nil)
        let session = OpenFoodFactsClient.ephemeralSession()
        #expect(session.configuration.httpCookieAcceptPolicy == .never)
        #expect(session.configuration.urlCache == nil)
    }

    @Test("the Israeli answer stands when the worldwide call fails")
    func worldFailureKeepsIsrael() async {
        let http = RoutedHTTP { request in
            Self.isIsraelOnly(request)
                ? .response(status: 200, body: RecordedOpenFoodFacts.searchHummusIsrael)
                : .failure(.timedOut)
        }
        guard case .found(let products) = await client(http).search("hummus") else {
            Issue.record("expected found")
            return
        }
        #expect(products.count == 3)
    }

    @Test("a text with nothing searchable sends nothing")
    func nothingSent() async {
        let http = RecordedHTTP(.response(status: 200, body: RecordedOpenFoodFacts.searchEmpty))
        #expect(await client(http).search(" ? ") == .noResults)
        #expect(http.requests.isEmpty)
    }

    @Test("brand tags and plain brand strings both give the first maker")
    func brands() {
        #expect(OpenFoodFactsClient.searchBrand(["xx:Tzabar", "en:other"]) == "Tzabar")
        #expect(OpenFoodFactsClient.searchBrand("Strauss, Sabra") == "Strauss")
        #expect(OpenFoodFactsClient.searchBrand(["  "]) == nil)
        #expect(OpenFoodFactsClient.searchBrand(nil) == nil)
        #expect(OpenFoodFactsClient.searchBrand(["M&M's"]) == "M&M's")
    }
}

/// A flag the routed HTTP double reads from another thread.
private final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var _value: Bool
    init(_ value: Bool) { _value = value }
    var value: Bool {
        get { lock.withLock { _value } }
        set { lock.withLock { _value = newValue } }
    }
}
