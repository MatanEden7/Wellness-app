import Testing
import Foundation
import WellnessModels
import WellnessDomain
import WellnessTestSupport
@testable import WellnessServices

@Suite("Open Food Facts client (Q2)")
struct OpenFoodFactsTests {
    @Test("a recorded product reads as a per-100 g food with its Hebrew name and first brand")
    func parsesHebrewProduct() async throws {
        let http = RecordedHTTP(.response(status: 200, body: RecordedOpenFoodFacts.hummus))
        let result = await OpenFoodFactsClient(http: http).product(barcode: "7290000066318")
        guard case .found(let product) = result else {
            Issue.record("expected found, got \(result)")
            return
        }
        #expect(product.barcode == "7290000066318")
        #expect(product.name == "חומוס צבר")
        #expect(product.brand == "צבר")
        #expect(product.kcalPer100g == 281)
        #expect(product.proteinPer100g == 7.2)   // sent as a string
        #expect(product.carbsPer100g == 11)
        #expect(product.fatPer100g == 23.5)

        let food = product.food(id: "new", now: referenceNow)
        #expect(food.unit == FoodServingUnit.per100g.rawValue)
        #expect(food.kcalPerUnit == 281)
        #expect(food.barcode == "7290000066318")
        #expect(food.brand == "צבר")
        #expect(food.isStarter == false)
    }

    @Test("energy only in kJ is converted to kcal; no Hebrew name falls back to the product name")
    func kilojoulesAndFallbackName() async throws {
        let http = RecordedHTTP(.response(status: 200, body: RecordedOpenFoodFacts.kilojoulesOnly))
        let result = await OpenFoodFactsClient(http: http).product(barcode: "5449000000996")
        guard case .found(let product) = result else {
            Issue.record("expected found, got \(result)")
            return
        }
        #expect(product.name == "Cola")
        #expect(product.brand == nil)
        #expect(abs((product.kcalPer100g ?? 0) - 180 / 4.184) < 0.001)
    }

    @Test("a 404 with status 0 is not found")
    func notFound() async {
        let http = RecordedHTTP(.response(status: 404, body: RecordedOpenFoodFacts.notFound))
        #expect(await OpenFoodFactsClient(http: http).product(barcode: "7290000000000") == .notFound)
        // status 0 with HTTP 200 too
        let ok = RecordedHTTP(.response(status: 200, body: RecordedOpenFoodFacts.notFound))
        #expect(await OpenFoodFactsClient(http: ok).product(barcode: "7290000000000") == .notFound)
    }

    @Test("no connection, a timeout, a server error or a garbled body read as offline",
          arguments: [
            RecordedHTTP.Reply.failure(.notConnectedToInternet),
            .failure(.timedOut),
            .response(status: 503, body: "busy"),
            .response(status: 200, body: "<html>"),
          ])
    func offline(reply: RecordedHTTP.Reply) async {
        let http = RecordedHTTP(reply)
        #expect(await OpenFoodFactsClient(http: http).product(barcode: "7290000066318") == .offline)
    }

    @Test("something that isn't a barcode is not looked up", arguments: ["", "123", "12345678901234567", "72900A0066318", "７２９０００００６６３１８"])
    func invalidBarcodeNeverSent(code: String) async {
        let http = RecordedHTTP(.response(status: 200, body: RecordedOpenFoodFacts.hummus))
        #expect(await OpenFoodFactsClient(http: http).product(barcode: code) == .notFound)
        #expect(http.requests.isEmpty)
    }

    @Test("the request carries only the barcode: generic User-Agent, no cookies, short timeout")
    func requestCarriesNothingPersonal() async throws {
        let http = RecordedHTTP(.response(status: 200, body: RecordedOpenFoodFacts.hummus))
        _ = await OpenFoodFactsClient(http: http).product(barcode: " 7290000066318 ")
        let request = try #require(http.requests.first)
        let url = try #require(request.url)
        #expect(url.host() == "world.openfoodfacts.org")
        #expect(url.path() == "/api/v2/product/7290000066318.json")
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(query.map(\.name) == ["fields"])
        #expect(request.httpMethod == "GET")
        #expect(request.httpBody == nil)
        #expect(request.httpShouldHandleCookies == false)
        #expect(request.timeoutInterval <= 10)
        #expect(request.value(forHTTPHeaderField: "User-Agent") == "WellnessX-iOS/1.0")
        let headers = Set((request.allHTTPHeaderFields ?? [:]).keys)
        #expect(headers == ["User-Agent", "Accept"])
    }

    @Test("the app session is ephemeral: no cookies, no cache, short timeout")
    func ephemeralSession() {
        let config = OpenFoodFactsClient.ephemeralSession().configuration
        #expect(config.httpShouldSetCookies == false)
        #expect(config.urlCache == nil)
        #expect(config.timeoutIntervalForRequest == OpenFoodFactsClient.timeout)
    }
}

@Suite("FoodNutritionMath — per-100 g products")
struct Per100gProductMathTests {
    @Test("implausible label values become 0 for review")
    func implausibleValuesDropped() {
        let food = FoodNutritionMath.per100gFood(
            id: "x", name: "X", brand: nil, barcode: "12345678",
            kcal: 2000, protein: -1, carbs: .nan, fat: 101, now: referenceNow)
        #expect(food.kcalPerUnit == 0)
        #expect(food.proteinPerUnit == 0)
        #expect(food.carbsPerUnit == 0)
        #expect(food.fatPerUnit == 0)
    }

    @Test("a 30 g serving of a per-100 g product is 30 % of the label")
    func servingMath() {
        let food = FoodNutritionMath.per100gFood(
            id: "x", name: "X", brand: nil, barcode: nil,
            kcal: 281, protein: 7.2, carbs: 11, fat: 23.5, now: referenceNow)
        let macros = FoodNutritionMath.computeMacrosFromDisplay(food, displayQuantity: 30)
        #expect(abs(macros.kcal - 84.3) < 0.0001)
        #expect(abs(macros.fat - 7.05) < 0.0001)
    }
}
