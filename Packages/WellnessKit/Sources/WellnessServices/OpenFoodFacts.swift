import Foundation
import WellnessModels
import WellnessDomain

// MARK: - Barcode product lookup (Epic Q, Q2)

/// A product found online by its barcode, per 100 g. Every nutrient is optional:
/// labels are often incomplete, and the user reviews the values before saving.
public struct OnlineFoodProduct: Equatable, Sendable {
    public var barcode: String
    public var name: String
    public var brand: String?
    public var kcalPer100g: Double?
    public var proteinPer100g: Double?
    public var carbsPer100g: Double?
    public var fatPer100g: Double?

    public init(
        barcode: String, name: String, brand: String? = nil,
        kcalPer100g: Double? = nil, proteinPer100g: Double? = nil,
        carbsPer100g: Double? = nil, fatPer100g: Double? = nil
    ) {
        self.barcode = barcode
        self.name = name
        self.brand = brand
        self.kcalPer100g = kcalPer100g
        self.proteinPer100g = proteinPer100g
        self.carbsPer100g = carbsPer100g
        self.fatPer100g = fatPer100g
    }

    /// The product as an unsaved per-100 g food, barcode attached when it is one (values through
    /// `FoodNutritionMath`, so an implausible label value becomes 0 to review).
    public func food(id: String, now: Date) -> FoodItem {
        FoodNutritionMath.per100gFood(
            id: id, name: name, brand: brand, barcode: Barcode.normalized(barcode),
            kcal: kcalPer100g, protein: proteinPer100g, carbs: carbsPer100g, fat: fatPer100g,
            now: now)
    }
}

/// What an online barcode lookup came back with.
public enum OnlineProductResult: Equatable, Sendable {
    case found(OnlineFoodProduct)
    /// The database answered and does not know this barcode (or it isn't one).
    case notFound
    /// No answer: no connection, a timeout or a server error.
    case offline
}

/// Looks a product up online by barcode. The only data that leaves the device is
/// the barcode number itself (see the privacy policy).
public protocol OnlineProductLookup: Sendable {
    func product(barcode: String) async -> OnlineProductResult
}

/// The one HTTP call the lookup makes; `URLSession` in the app, a recorded
/// response in tests.
public protocol HTTPGetting: Sendable {
    func get(_ request: URLRequest) async throws -> (Data, URLResponse)
}

extension URLSession: HTTPGetting {
    public func get(_ request: URLRequest) async throws -> (Data, URLResponse) {
        try await data(for: request)
    }
}

/// Barcodes the scanner reads: EAN-8, UPC-A (12), EAN-13 and GTIN-14, digits only.
public enum Barcode {
    public static func normalized(_ raw: String) -> String? {
        let code = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (8...14).contains(code.count), code.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return code
    }
}

/// Open Food Facts (openfoodfacts.org): free, no key, per-100 g nutrition. One GET
/// per lookup with a generic User-Agent, an ephemeral session (no cookies, no
/// cache) and a short timeout. Nothing but the barcode is sent.
public struct OpenFoodFactsClient: OnlineProductLookup {
    public static let baseURL = URL(string: "https://world.openfoodfacts.org/api/v2/product/")!
    /// The app's generic name and version: no device, user or contact details.
    public static let userAgent = "WellnessX-iOS/1.0"
    public static let timeout: TimeInterval = 6
    /// Only the fields the food editor needs.
    static let fields = "code,product_name,product_name_he,product_name_en,brands,nutriments"

    /// Internal: the name search (OpenFoodFactsSearch.swift) uses the same session.
    let http: any HTTPGetting
    /// Open Food Facts' search rate limit, shared by every client in the app
    /// (see `RequestBudget.openFoodFactsSearch`). Internal: used by the name search.
    let searchBudget: RequestBudget

    public init(
        http: any HTTPGetting = OpenFoodFactsClient.ephemeralSession(),
        searchBudget: RequestBudget = .openFoodFactsSearch
    ) {
        self.http = http
        self.searchBudget = searchBudget
    }

    public static func ephemeralSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout * 2
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }

    /// The request for one barcode; nil when `barcode` isn't one.
    public static func request(barcode: String) -> URLRequest? {
        guard let code = Barcode.normalized(barcode),
              var components = URLComponents(
                url: baseURL.appendingPathComponent("\(code).json"), resolvingAgainstBaseURL: false)
        else { return nil }
        components.queryItems = [URLQueryItem(name: "fields", value: fields)]
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.httpMethod = "GET"
        request.httpShouldHandleCookies = false
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    public func product(barcode: String) async -> OnlineProductResult {
        guard let request = Self.request(barcode: barcode),
              let code = Barcode.normalized(barcode) else { return .notFound }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await http.get(request)
        } catch {
            return .offline
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 200
        // Open Food Facts answers an unknown barcode with 404 and a JSON body.
        if status == 404 { return .notFound }
        guard (200..<300).contains(status) else { return .offline }
        return Self.parse(data, barcode: code)
    }

    /// Reads an Open Food Facts v2 product response.
    public static func parse(_ data: Data, barcode: String) -> OnlineProductResult {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return .offline
        }
        guard number(root["status"]) == 1, let product = root["product"] as? [String: Any] else {
            return .notFound
        }
        let nutriments = product["nutriments"] as? [String: Any] ?? [:]
        let kcal = number(nutriments["energy-kcal_100g"])
            ?? number(nutriments["energy_100g"]).map(FoodNutritionMath.kcal(fromKilojoules:))
            ?? number(nutriments["energy-kj_100g"]).map(FoodNutritionMath.kcal(fromKilojoules:))
        let name = ["product_name_he", "product_name", "product_name_en"]
            .lazy.compactMap { text(product[$0]) }.first
        // A record with neither a name nor calories gives the editor nothing.
        if name == nil && kcal == nil { return .notFound }
        return .found(makeProduct(barcode, name: name ?? "", product: product, nutriments: nutriments, kcal: kcal))
    }

    private static func makeProduct(
        _ barcode: String, name: String, product: [String: Any], nutriments: [String: Any], kcal: Double?
    ) -> OnlineFoodProduct {
        // `brands` is a comma-separated list; the first one is the maker.
        let brand = text(product["brands"])?
            .split(separator: ",").first
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .flatMap { $0.isEmpty ? nil : $0 }
        return OnlineFoodProduct(
            barcode: barcode, name: name, brand: brand,
            kcalPer100g: kcal,
            proteinPer100g: number(nutriments["proteins_100g"]),
            carbsPer100g: number(nutriments["carbohydrates_100g"]),
            fatPer100g: number(nutriments["fat_100g"]))
    }

    /// Open Food Facts sends numbers as JSON numbers or as strings.
    static func number(_ value: Any?) -> Double? {
        switch value {
        case let n as NSNumber where CFGetTypeID(n) != CFBooleanGetTypeID():
            let d = n.doubleValue
            return d.isFinite ? d : nil
        case let s as String:
            return Double(s.trimmingCharacters(in: .whitespaces)).flatMap { $0.isFinite ? $0 : nil }
        default:
            return nil
        }
    }

    private static func text(_ value: Any?) -> String? {
        guard let s = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else {
            return nil
        }
        return s
    }
}
