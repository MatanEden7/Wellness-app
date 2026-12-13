import Foundation
import WellnessDomain

// MARK: - Search by name (Roadmap L10)

/// What an online name search came back with.
public enum OnlineFoodSearchResult: Equatable, Sendable {
    /// Products to pick from, Israeli ones first. Never empty.
    case found([OnlineFoodProduct])
    /// The database answered and has nothing usable for this text.
    case noResults
    /// No answer: no connection, a timeout or a server error.
    case offline
}

/// Searches products online by name. The only data that leaves the device is the
/// search text itself (see the privacy policy). Only ever called after the user
/// taps "search online", never as they type into the local search.
public protocol OnlineFoodSearching: Sendable {
    func search(_ text: String) async -> OnlineFoodSearchResult
}

extension OnlineFoodProduct {
    /// All four per-100 g values are present. An incomplete product is still
    /// offered, marked, and the editor asks the user to fill the gaps.
    public var isComplete: Bool {
        kcalPer100g != nil && proteinPer100g != nil && carbsPer100g != nil && fatPer100g != nil
    }
}

/// The text as it is sent: trimmed, query-syntax characters dropped (the search
/// service reads `"`, `:`, `(`… as operators), spaces collapsed, at most
/// `maxLength` characters. Nil when nothing searchable is left (fewer than 2 letters).
public enum FoodSearchText {
    public static let maxLength = 60

    public static func normalized(_ raw: String) -> String? {
        let operators = CharacterSet(charactersIn: "\"'`:()[]{}<>^~*?\\/!+-&|=,;")
        let cleaned = raw.unicodeScalars.map { operators.contains($0) || CharacterSet.controlCharacters.contains($0) ? " " : Character($0) }
        let words = String(cleaned).split(whereSeparator: \.isWhitespace)
        let text = String(words.joined(separator: " ").prefix(maxLength)).trimmingCharacters(in: .whitespaces)
        guard text.filter({ $0.isLetter || $0.isNumber }).count >= 2 else { return nil }
        return text
    }

    /// The in-memory cache key: case and spacing don't make a new search.
    public static func cacheKey(_ raw: String) -> String? {
        normalized(raw)?.lowercased()
    }
}

extension OpenFoodFactsClient: OnlineFoodSearching {
    /// Open Food Facts' full-text search service (the older `cgi/search.pl` now
    /// requires an account).
    public static let searchURL = URL(string: "https://search.openfoodfacts.org/search")!
    /// One page of results is plenty to pick from.
    public static let searchPageSize = 20
    /// Fewer Israeli results than this and a second, worldwide search fills the list.
    public static let israelEnoughResults = 5
    static let searchFields = "code,product_name,product_name_he,product_name_en,brands,nutriments"

    /// The search request: the text (Israeli products only when `israelOnly`) and
    /// nothing else — no device, user, language or location details.
    public static func searchRequest(text raw: String, israelOnly: Bool) -> URLRequest? {
        guard let text = FoodSearchText.normalized(raw),
              var components = URLComponents(url: searchURL, resolvingAgainstBaseURL: false)
        else { return nil }
        let query = israelOnly ? "\(text) countries:\"en:israel\"" : text
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "page_size", value: String(searchPageSize)),
            URLQueryItem(name: "fields", value: searchFields),
        ]
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.httpMethod = "GET"
        request.httpShouldHandleCookies = false
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    /// Israel first; when that finds only a few, a worldwide search adds more
    /// (Israeli products stay on top, duplicates dropped).
    public func search(_ text: String) async -> OnlineFoodSearchResult {
        guard let israel = Self.searchRequest(text: text, israelOnly: true),
              let world = Self.searchRequest(text: text, israelOnly: false) else { return .noResults }
        guard let local = await fetch(israel) else { return .offline }
        if local.count >= Self.israelEnoughResults { return .found(local) }
        if Task.isCancelled { return local.isEmpty ? .offline : .found(local) }
        // The Israeli answer stands even if the second call fails.
        let more = await fetch(world) ?? []
        var seen = Set(local.map(Self.identity))
        var merged = local
        for product in more where seen.insert(Self.identity(product)).inserted {
            merged.append(product)
        }
        return merged.isEmpty ? .noResults : .found(Array(merged.prefix(Self.searchPageSize)))
    }

    private static func identity(_ product: OnlineFoodProduct) -> String {
        product.barcode.isEmpty ? "name:\(product.name.lowercased())|\(product.brand?.lowercased() ?? "")" : product.barcode
    }

    /// Nil = no usable answer (offline, server error, garbled body).
    private func fetch(_ request: URLRequest) async -> [OnlineFoodProduct]? {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await http.get(request)
        } catch {
            return nil
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 200
        guard (200..<300).contains(status) else { return nil }
        return Self.parseSearch(data)
    }

    /// Reads a search response. Hits with no name or no calories are skipped:
    /// they give the editor nothing to start from.
    public static func parseSearch(_ data: Data) -> [OnlineFoodProduct]? {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let hits = root["hits"] as? [[String: Any]] else { return nil }
        return hits.compactMap { hit in
            let nutriments = hit["nutriments"] as? [String: Any] ?? [:]
            guard let name = ["product_name_he", "product_name", "product_name_en"]
                    .lazy.compactMap({ searchText(hit[$0]) }).first,
                  let kcal = number(nutriments["energy-kcal_100g"])
                    ?? number(nutriments["energy-kj_100g"]).map(FoodNutritionMath.kcal(fromKilojoules:))
                    ?? number(nutriments["energy_100g"]).map(FoodNutritionMath.kcal(fromKilojoules:))
            else { return nil }
            let code = (hit["code"] as? String).flatMap(Barcode.normalized) ?? ""
            return OnlineFoodProduct(
                barcode: code, name: name, brand: searchBrand(hit["brands"]),
                kcalPer100g: kcal,
                proteinPer100g: number(nutriments["proteins_100g"]),
                carbsPer100g: number(nutriments["carbohydrates_100g"]),
                fatPer100g: number(nutriments["fat_100g"]))
        }
    }

    /// The search service sends brands as a list of tags (`"xx:Tzabar"`); the
    /// product API as one comma-separated string. The first one is the maker.
    static func searchBrand(_ value: Any?) -> String? {
        let first: String?
        switch value {
        case let list as [Any]: first = list.lazy.compactMap { $0 as? String }.first
        case let s as String: first = s.split(separator: ",").first.map(String.init)
        default: first = nil
        }
        guard var brand = first?.trimmingCharacters(in: .whitespaces) else { return nil }
        // Strip a language prefix such as "xx:" or "en:".
        if let colon = brand.firstIndex(of: ":"),
           brand.distance(from: brand.startIndex, to: colon) == 2,
           brand[..<colon].allSatisfy({ $0.isASCII && $0.isLetter }) {
            brand = String(brand[brand.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
        }
        return brand.isEmpty ? nil : brand
    }

    private static func searchText(_ value: Any?) -> String? {
        guard let s = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else {
            return nil
        }
        return s
    }
}
