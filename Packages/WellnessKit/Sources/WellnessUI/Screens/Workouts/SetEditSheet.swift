import SwiftUI
import WellnessModels

/// Edit or delete a logged set — the reps and weight actually lifted (WO-1).
struct SetEditSheet: View {
    @Environment(\.dismiss) private var dismiss

    let entry: SetEntry
    let unit: String
    let onSave: (SetEntry) -> Void
    let onDelete: (SetEntry) -> Void

    @State private var reps: Int
    @State private var weight: Double

    init(
        entry: SetEntry, unit: String,
        onSave: @escaping (SetEntry) -> Void,
        onDelete: @escaping (SetEntry) -> Void
    ) {
        self.entry = entry
        self.unit = unit
        self.onSave = onSave
        self.onDelete = onDelete
        _reps = State(initialValue: entry.reps)
        _weight = State(initialValue: entry.weight ?? 0)
    }

    private var showsWeight: Bool { ExerciseUnit(legacy: unit)?.isLoaded ?? true }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper(value: $reps, in: 1...500) {
                        HStack {
                            Text("reps", bundle: .module)
                            Spacer()
                            Text("\(reps)").foregroundStyle(.secondary)
                        }
                    }
                    if showsWeight {
                        HStack {
                            Text("weight", bundle: .module)
                            Spacer()
                            TextField("0", value: $weight, format: .number)
                                .frame(width: 80)
                                .multilineTextAlignment(.trailing)
                                #if os(iOS)
                                .keyboardType(.decimalPad)
                                #endif
                            Text(weightUnitLabel(unit)).foregroundStyle(.secondary)
                        }
                    }
                }
                Section {
                    Button(role: .destructive) {
                        onDelete(entry)
                        dismiss()
                    } label: {
                        Text("deleteSet", bundle: .module)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .navigationTitle(Text("editSet", bundle: .module))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("cancel", bundle: .module) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        var updated = entry
                        updated.reps = reps
                        updated.weight = showsWeight && weight > 0 ? weight : nil
                        onSave(updated)
                        dismiss()
                    } label: { Text("save", bundle: .module) }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
