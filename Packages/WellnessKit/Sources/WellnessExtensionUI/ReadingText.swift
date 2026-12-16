import Foundation
import WellnessServices
import WellnessWidgetsUI

public extension HomeWidgetReading {
    /// The value as the widgets write it: h:mm for a fast, one decimal for hours and kg.
    var valueText: String {
        let v = value ?? 0
        if unit == .duration {
            let minutes = Int(v)
            return "\(minutes / 60):" + String(format: "%02d", minutes % 60)
        }
        return v.formatted(.number.precision(.fractionLength(unit.decimals)))
    }

    /// The value with its localized unit ("1,240 kcal").
    var valueWithUnit: String {
        [valueText, HomeWidgetCopy.unit(unit, value: value)].compactMap { $0 }.joined(separator: " ")
    }

    var isRunningFast: Bool { unit == .duration && empty == nil && date != nil }
}
