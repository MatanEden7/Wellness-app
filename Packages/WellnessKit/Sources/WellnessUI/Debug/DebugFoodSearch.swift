import Foundation
import WellnessServices

#if DEBUG
/// DEBUG-only online name search (L10) for the simulator and the screenshot tour.
///
/// `--fake-online-search <text>`: the food picker opens with that text typed and
/// the online search started. With it, any `--tour` or `--fake-scan`, the app uses
/// `DebugFoodSearch.Searcher` instead of Open Food Facts, so the tour never goes
/// online: "אין" finds nothing, "אופליין" is offline, "עמוס" gets no answer, anything else gives three
/// fixed Hebrew products (one with values missing).
public enum DebugFoodSearch {
    public static let argument = "--fake-online-search"

    public static var query: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: argument), args.indices.contains(i + 1) else { return nil }
        return args[i + 1]
    }

    /// True when the app must not search online for real.
    public static var usesFake: Bool {
        query != nil || DebugBarcode.fakeScan != nil || ProcessInfo.processInfo.arguments.contains("--tour")
    }

    public struct Searcher: OnlineFoodSearching {
        public init() {}

        public func search(_ text: String) async -> OnlineFoodSearchResult {
            switch text {
            case "אין": return .noResults
            case "אופליין": return .offline
            case "עמוס": return .unavailable
            default: return .found(Self.products)
            }
        }

        public static let products = [
            OnlineFoodProduct(barcode: "7290000066318", name: "חומוס צבר", brand: "צבר",
                              kcalPer100g: 281, proteinPer100g: 7.2, carbsPer100g: 11, fatPer100g: 23.5),
            OnlineFoodProduct(barcode: "7290000066325", name: "חומוס עם צנובר", brand: "דוגמה",
                              kcalPer100g: 300, proteinPer100g: 8, carbsPer100g: 12, fatPer100g: 25),
            OnlineFoodProduct(barcode: "", name: "סלט חומוס ביתי",
                              kcalPer100g: 250, proteinPer100g: nil, carbsPer100g: nil, fatPer100g: nil),
        ]
    }
}
#endif
