import SwiftUI
import WellnessDomain

/// After a label photo is read: the four values to check before they go into the
/// food. Values read with a guess (an OCR fix, an unclear unit or column, calories
/// that don't fit the macros) and values not read are marked, and VoiceOver says
/// so. Rows are form rows; the "Use these values" action is centered.
struct LabelReviewView: View {
    let onUse: (NutritionLabelReading) -> Void
    let onCancel: () -> Void
    /// What was read; the checked set is fixed at open, so an edited field keeps its mark.
    private let toCheck: Set<NutritionLabelField>
    private let original: NutritionLabelReading
    @State private var values: [NutritionLabelField: Double]

    init(reading: NutritionLabelReading, onUse: @escaping (NutritionLabelReading) -> Void,
         onCancel: @escaping () -> Void) {
        self.onUse = onUse
        self.onCancel = onCancel
        self.original = reading
        self.toCheck = reading.needsCheck
        var start: [NutritionLabelField: Double] = [:]
        for field in NutritionLabelField.allCases { start[field] = reading[field] ?? 0 }
        _values = State(initialValue: start)
    }

    private var valid: Bool { values.values.allSatisfy { $0.isFinite && $0 >= 0 } }

    var body: some View {
        Form {
            Section {
                ForEach(NutritionLabelField.allCases, id: \.self) { field in
                    row(field)
                }
            } header: {
                Text(basisText)
            } footer: {
                if !toCheck.isEmpty {
                    Label {
                        Text("labelReviewCheckFooter", bundle: .module)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                }
            }
            Section {
                Button {
                    var reading = original
                    for field in NutritionLabelField.allCases { reading[field] = values[field] }
                    onUse(reading)
                } label: {
                    Text("labelReviewUse", bundle: .module).frame(maxWidth: .infinity)
                }
                .disabled(!valid)
                .accessibilityIdentifier("labelReviewUse")
            }
        }
        .navigationTitle(Text("labelReviewTitle", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(action: onCancel) { Text("cancel", bundle: .module) }
            }
        }
    }

    private var basisText: String {
        if original.fromServing {
            if let grams = original.servingGrams {
                return String(localized: "labelReviewFromServing \(FoodNutritionMath.roundedInt(grams))", bundle: .module)
            }
            return String(localized: "labelReviewServingUnknown", bundle: .module)
        }
        return original.isPer100ml
            ? String(localized: "labelReviewPer100ml", bundle: .module)
            : String(localized: "labelReviewPer100g", bundle: .module)
    }

    private func title(_ field: NutritionLabelField) -> String {
        switch field {
        case .kcal: String(localized: "caloriesLabel", bundle: .module)
        case .protein: String(localized: "protein", bundle: .module)
        case .carbs: String(localized: "carbs", bundle: .module)
        case .fat: String(localized: "fat", bundle: .module)
        }
    }

    /// "Check" for a guessed value, "Not read" for a missing one.
    private func mark(_ field: NutritionLabelField) -> String? {
        guard toCheck.contains(field) else { return nil }
        return original[field] == nil
            ? String(localized: "labelReviewNotRead", bundle: .module)
            : String(localized: "labelReviewCheck", bundle: .module)
    }

    private func row(_ field: NutritionLabelField) -> some View {
        let note = mark(field)
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title(field))
                if let note {
                    Label(note, systemImage: "exclamationmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Spacer()
            TextField("0", value: Binding(get: { values[field] ?? 0 }, set: { values[field] = $0 }), format: .number)
                .frame(width: 80)
                .multilineTextAlignment(.trailing)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(note == nil ? Color.clear : Color.orange.opacity(0.15),
                            in: RoundedRectangle(cornerRadius: 6))
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
                .accessibilityLabel(Text(title(field)))
                .accessibilityHint(note.map { Text(verbatim: $0) } ?? Text(verbatim: ""))
        }
        .listRowBackground(note == nil ? nil : Color.orange.opacity(0.06))
        .accessibilityIdentifier("labelReview.\(field.rawValue)")
    }
}
