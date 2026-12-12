import Foundation
import WellnessServices

#if DEBUG
/// DEBUG-only barcode hooks for the simulator (no camera) and the screenshot tour.
///
/// `--fake-scan <digits>`: the scanner sheet delivers that barcode as soon as it
/// opens, and the food picker runs the scan flow when it opens. With it, the app
/// uses `DebugBarcode.Lookup` instead of Open Food Facts, so the tour never goes
/// online: `00000000` is not found, `11111111` is offline, anything else is a
/// fixed Hebrew product.
public enum DebugBarcode {
    public static let argument = "--fake-scan"

    public static var fakeScan: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: argument), args.indices.contains(i + 1) else { return nil }
        return Barcode.normalized(args[i + 1])
    }

    public struct Lookup: OnlineProductLookup {
        public init() {}

        public func product(barcode: String) async -> OnlineProductResult {
            switch barcode {
            case "00000000": return .notFound
            case "11111111": return .offline
            default:
                return .found(OnlineFoodProduct(
                    barcode: barcode, name: "יוגורט יווני 5%", brand: "דוגמה",
                    kcalPer100g: 97, proteinPer100g: 9, carbsPer100g: 4, fatPer100g: 5))
            }
        }
    }
}
#endif
