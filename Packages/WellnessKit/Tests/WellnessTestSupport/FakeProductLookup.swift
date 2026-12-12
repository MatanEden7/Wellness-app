import Foundation
import WellnessServices

/// An HTTP double that replays one recorded response (or fails like a dropped
/// connection) and keeps every request it was sent, so tests can check exactly
/// what would have left the device.
public final class RecordedHTTP: HTTPGetting, @unchecked Sendable {
    public enum Reply: Sendable {
        case response(status: Int, body: String)
        case failure(URLError.Code)
    }

    private let lock = NSLock()
    private var _requests: [URLRequest] = []
    private let reply: Reply

    public init(_ reply: Reply) { self.reply = reply }

    public var requests: [URLRequest] { lock.withLock { _requests } }

    public func get(_ request: URLRequest) async throws -> (Data, URLResponse) {
        lock.withLock { _requests.append(request) }
        switch reply {
        case .failure(let code):
            throw URLError(code)
        case .response(let status, let body):
            let response = HTTPURLResponse(
                url: request.url!, statusCode: status, httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json"])!
            return (Data(body.utf8), response)
        }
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
