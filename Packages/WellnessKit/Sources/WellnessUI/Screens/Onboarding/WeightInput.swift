import SwiftUI
import WellnessModels

enum WeightUnit: String, CaseIterable {
    case kg, lb
    static let lbPerKg = 2.20462262
}

/// Range-checked weight entry (SET-7). Free text with no range check fed 0 or
/// 900 kg straight into BMR/TDEE and the macro targets.
enum WeightEntry {
    static let kgRange: ClosedRange<Double> = BodyWeightEntry.validRangeKg

    /// The entered weight in kg, or nil when it isn't a number in range.
    /// Accepts a decimal comma.
    static func kg(from text: String, unit: WeightUnit) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(cleaned), value.isFinite else { return nil }
        let kg = unit == .kg ? value : value / WeightUnit.lbPerKg
        return kgRange.contains(kg) ? kg : nil
    }

    static func text(forKg kg: Double, unit: WeightUnit) -> String {
        let v = unit == .kg ? kg : kg * WeightUnit.lbPerKg
        return String(format: "%.1f", v)
    }
}

/// Which goals a person may pick, given who they are (PROD-1, PROD-2). Another
/// change adapts the target maths; this only gates the choice and says why.
enum GoalEligibility {
    enum Restriction { case underEighteen, underweight }

    static let adultAge = 18
    static let underweightBMI = 18.5

    static func bmi(weightKg: Double, heightCm: Int) -> Double {
        let m = Double(heightCm) / 100
        return m > 0 ? weightKg / (m * m) : 0
    }

    /// Why fat loss isn't offered, or nil when it is.
    static func fatLossRestriction(ageYears: Int, weightKg: Double, heightCm: Int) -> Restriction? {
        if ageYears < adultAge { return .underEighteen }
        if bmi(weightKg: weightKg, heightCm: heightCm) < underweightBMI { return .underweight }
        return nil
    }
}

/// Weight field with a kg/lb switch. Publishes kg and validity.
struct WeightInput: View {
    @Binding var weightKg: Double
    @Binding var isValid: Bool

    @State private var unit: WeightUnit = .kg
    @State private var text = ""

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack {
                Text("weight", bundle: .module)
                Spacer()
                TextField(String(localized: "weight", bundle: .module), text: $text)
                    .frame(width: 80)
                    .multilineTextAlignment(.trailing)
                    #if os(iOS)
                    .keyboardType(.decimalPad)
                    #endif
                Picker(String(localized: "weight", bundle: .module), selection: $unit) {
                    Text("kg", bundle: .module).tag(WeightUnit.kg)
                    Text("lb", bundle: .module).tag(WeightUnit.lb)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 100)
            }
            if !valid {
                Text("weightOutOfRange", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .onAppear { text = WeightEntry.text(forKg: weightKg, unit: unit); isValid = valid }
        .onChange(of: text) { _, _ in commit() }
        .onChange(of: unit) { old, new in
            // Re-express the same weight in the new unit.
            if let kg = WeightEntry.kg(from: text, unit: old) {
                text = WeightEntry.text(forKg: kg, unit: new)
            }
            commit()
        }
    }

    private var valid: Bool { WeightEntry.kg(from: text, unit: unit) != nil }

    private func commit() {
        if let kg = WeightEntry.kg(from: text, unit: unit) { weightKg = kg }
        isValid = valid
    }
}
