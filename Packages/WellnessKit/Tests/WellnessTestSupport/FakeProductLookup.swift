import Foundation
import WellnessServices

/// An HTTP double that replays one recorded response (or fails like a dropped
/// connection) and keeps every request it was sent, so tests can check exactly
/// what would have left the device.
public final class RecordedHTTP: HTTPGetting, @unchecked Sendable {
    public enum Reply: Sendable {
        case response(status: Int, body: String)
        case failure(URLError.Code)
        /// HTTP 429 Too Many Requests, with a Retry-After header when given.
        case rateLimited(retryAfter: String?)

        /// The response the double hands back for `request` (nil for a failure).
        func response(for request: URLRequest) -> (Data, URLResponse)? {
            switch self {
            case .failure: return nil
            case .response(let status, let body):
                return (Data(body.utf8), HTTPURLResponse(
                    url: request.url!, statusCode: status, httpVersion: "HTTP/1.1",
                    headerFields: ["Content-Type": "application/json"])!)
            case .rateLimited(let retryAfter):
                var headers = ["Content-Type": "text/html"]
                headers["Retry-After"] = retryAfter
                return (Data("Too Many Requests".utf8), HTTPURLResponse(
                    url: request.url!, statusCode: 429, httpVersion: "HTTP/1.1", headerFields: headers)!)
            }
        }
    }

    private let lock = NSLock()
    private var _requests: [URLRequest] = []
    private let reply: Reply

    public init(_ reply: Reply) { self.reply = reply }

    public var requests: [URLRequest] { lock.withLock { _requests } }

    public func get(_ request: URLRequest) async throws -> (Data, URLResponse) {
        lock.withLock { _requests.append(request) }
        if case .failure(let code) = reply { throw URLError(code) }
        return reply.response(for: request)!
    }
}

/// An online lookup that answers from a table; unknown barcodes are not found.
/// `offline` makes every lookup fail like a phone with no connection.
public final class FakeOnlineProductLookup: OnlineProductLookup, @unchecked Sendable {
    private let lock = NSLock()
    private var _lookups: [String] = []
    public var products: [String: OnlineFoodProduct]
    public var offline: Bool

    public init(products: [OnlineFoodProduct] = [], offline: Bool = false) {
        self.products = Dictionary(products.map { ($0.barcode, $0) }, uniquingKeysWith: { a, _ in a })
        self.offline = offline
    }

    /// Every barcode looked up, in order.
    public var lookups: [String] { lock.withLock { _lookups } }

    public func product(barcode: String) async -> OnlineProductResult {
        lock.withLock { _lookups.append(barcode) }
        if offline { return .offline }
        return products[barcode].map(OnlineProductResult.found) ?? .notFound
    }
}

/// Open Food Facts v2 responses recorded for the tests (trimmed to the fields the
/// client asks for; values as the API returns them, strings and numbers mixed).
public enum RecordedOpenFoodFacts {
    /// A product with a Hebrew name, an English name and full per-100 g nutrition.
    public static let hummus = #"""
    {"code":"7290000066318","product":{"brands":"צבר, Strauss","code":"7290000066318","nutriments":{"carbohydrates_100g":11,"energy-kcal_100g":281,"energy_100g":1176,"fat_100g":23.5,"proteins_100g":"7.2","salt_100g":1.1},"product_name":"Hummus","product_name_en":"Hummus","product_name_he":"חומוס צבר"},"status":1,"status_verbose":"product found"}
    """#

    /// Only energy in kJ, no Hebrew name, no brand.
    public static let kilojoulesOnly = #"""
    {"code":"5449000000996","product":{"code":"5449000000996","nutriments":{"carbohydrates_100g":10.6,"energy_100g":180,"fat_100g":0,"proteins_100g":0},"product_name":"Cola"},"status":1,"status_verbose":"product found"}
    """#

    /// What the API sends for a barcode it does not know (with HTTP 404).
    public static let notFound = #"""
    {"code":"7290000000000","status":0,"status_verbose":"product not found"}
    """#
}

// MARK: - Online name search (L10)

/// An HTTP double that answers each request by its URL (`route` sees the full
/// request) and keeps every request, for flows that make more than one call.
public final class RoutedHTTP: HTTPGetting, @unchecked Sendable {
    private let lock = NSLock()
    private var _requests: [URLRequest] = []
    private let route: @Sendable (URLRequest) -> RecordedHTTP.Reply

    public init(_ route: @escaping @Sendable (URLRequest) -> RecordedHTTP.Reply) { self.route = route }

    public var requests: [URLRequest] { lock.withLock { _requests } }

    public func get(_ request: URLRequest) async throws -> (Data, URLResponse) {
        lock.withLock { _requests.append(request) }
        let reply = route(request)
        if case .failure(let code) = reply { throw URLError(code) }
        return reply.response(for: request)!
    }
}

/// An online name search that answers from a table keyed by the exact text sent;
/// unknown texts find nothing. `offline` fails every search. `gate`, when set,
/// holds each search until the test opens it (to cancel one in flight).
public final class FakeOnlineFoodSearch: OnlineFoodSearching, @unchecked Sendable {
    private let lock = NSLock()
    private var _searches: [String] = []
    public var results: [String: [OnlineFoodProduct]]
    public var offline: Bool
    /// Every search gets no answer (timeout / busy / rate limit).
    public var unavailable = false
    public var gate: AsyncGate?

    public init(results: [String: [OnlineFoodProduct]] = [:], offline: Bool = false) {
        self.results = results
        self.offline = offline
    }

    /// Every text searched, in order.
    public var searches: [String] { lock.withLock { _searches } }

    public func search(_ text: String) async -> OnlineFoodSearchResult {
        lock.withLock { _searches.append(text) }
        if let gate { await gate.wait() }
        if offline { return .offline }
        if unavailable { return .unavailable }
        let found = results[text] ?? []
        return found.isEmpty ? .noResults : .found(found)
    }
}

/// A one-shot latch: `wait()` suspends until `open()` (or returns at once after it).
public actor AsyncGate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    public init() {}

    public func wait() async {
        if isOpen { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    public func open() {
        isOpen = true
        waiters.forEach { $0.resume() }
        waiters.removeAll()
    }
}

extension RecordedOpenFoodFacts {
    /// A search answer as search.openfoodfacts.org sends it: brands as language-tagged
    /// lists, one hit without macros, one without calories (skipped), one in kJ only.
    public static let searchHummusIsrael = #"""
    {"hits":[
      {"code":"7290010346004","brands":["xx:picnic"],"nutriments":{"energy-kcal_100g":304.0,"fat_100g":24.0,"carbohydrates_100g":11.7,"proteins_100g":8.6},"product_name":"Hummus","product_name_he":"חומוס פיקניק"},
      {"code":"7290003727667","brands":["xx:צבר"],"nutriments":{"energy-kcal_100g":"281"},"product_name":"חומוס"},
      {"code":"7290000000017","product_name":"חומוס בלי ערכים","nutriments":{}},
      {"code":"not-a-code","product_name":"Hummus kJ","nutriments":{"energy-kj_100g":1046,"proteins_100g":7,"carbohydrates_100g":10,"fat_100g":20}}
    ],"page":1,"page_size":20,"count":4}
    """#

    /// A worldwide answer that repeats one Israeli product and adds another.
    public static let searchHummusWorld = #"""
    {"hits":[
      {"code":"7290010346004","brands":["xx:picnic"],"nutriments":{"energy-kcal_100g":304.0,"fat_100g":24.0,"carbohydrates_100g":11.7,"proteins_100g":8.6},"product_name":"Hummus"},
      {"code":"0858360005162","nutriments":{"energy-kcal_100g":400.0,"fat_100g":15.0,"carbohydrates_100g":52.0,"proteins_100g":12.0},"product_name":"Hummus with crackers"}
    ],"page":1,"page_size":20,"count":2}
    """#

    public static let searchEmpty = #"{"hits":[],"page":1,"page_size":20,"count":0}"#
}
