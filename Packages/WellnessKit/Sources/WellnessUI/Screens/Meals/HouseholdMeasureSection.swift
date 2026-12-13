import SwiftUI
import WellnessCatalog
import WellnessDomain
import WellnessModels

/// "2 slices" instead of grams: pick one of the food's household measures
/// (Tzameret's weight-per-unit table) and a count; the amount above stays in
/// grams and is what gets logged (`FoodItem` keeps one serving unit, so the
/// measure itself is not stored with the meal item). Nothing when the food has none.
struct HouseholdMeasureSection: View {
    let measures: [HouseholdMeasure]
    @Binding var grams: Double

    @State private var selected: String?
    @State private var count: Double = 1

    private var current: HouseholdMeasure? {
        selected.flatMap { code in measures.first { $0.code == code } }
    }

    var body: some View {
        if !measures.isEmpty {
            Section {
                Picker(String(localized: "householdMeasure", bundle: .module), selection: $selected) {
                    Text("measureGrams", bundle: .module).tag(String?.none)
                    ForEach(measures) { m in
                        Text(verbatim: "\(m.name(currentUnitLanguage())) · \(gramsValue(m.grams.rounded()))")
                            .tag(Optional(m.code))
                    }
                }
                .accessibilityIdentifier("householdMeasurePicker")
                if let m = current {
                    HStack {
                        TextField(String(localized: "measureCount", bundle: .module), value: $count, format: .number)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            .frame(width: 80)
                        Text(verbatim: m.name(currentUnitLanguage()))
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 12) {
                        ForEach([0.5, 1, 2, 3], id: \.self) { q in
                            Button(q.formatted()) { count = q }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                        }
                    }
                }
            } header: {
                Text("householdMeasures", bundle: .module)
            } footer: {
                if current != nil {
                    Text("measureTotal \(gramsValue(grams.rounded()))", bundle: .module)
                }
            }
            .onChange(of: selected) { count = 1; apply() }
            .onChange(of: count) { apply() }
        }
    }

    private func apply() {
        guard let m = current else { return }
        grams = FoodNutritionMath.grams(ofMeasures: count, gramsPerMeasure: m.grams)
    }
}
