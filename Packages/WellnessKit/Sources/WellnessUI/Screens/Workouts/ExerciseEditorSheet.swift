import SwiftUI
import WellnessModels
import WellnessStores

struct ExerciseEditorSheet: View {
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    @Environment(\.dismiss) private var dismiss

    let existingExercise: Exercise?

    @State private var name = ""
    @State private var primaryMuscle = ""
    @State private var unit = "kg"
    @State private var notes = ""
    @State private var selectedEquipment: Set<Equipment> = []
    @State private var isSaving = false
    @State private var showDeleteConfirm = false

    private var isNew: Bool { existingExercise == nil }

    init(exercise: Exercise?) {
        self.existingExercise = exercise
    }

    var body: some View {
        Form {
            Section {
                TextField(String(localized: "exerciseName", bundle: .module), text: $name)
                Picker(String(localized: "primaryMuscle", bundle: .module), selection: $primaryMuscle) {
                    Text("none", bundle: .module).tag("")
                    ForEach(MuscleGroup.allCases, id: \.rawValue) { muscle in
                        Text(muscleLabel(muscle.rawValue)).tag(muscle.rawValue)
                    }
                }
                Picker(String(localized: "weightUnit", bundle: .module), selection: $unit) {
                    // Stored spellings match the catalog ("min", "band"); `lbs` is not
                    // offered (GAP-12).
                    Text(weightUnitLabel("kg")).tag("kg")
                    Text(weightUnitLabel("bodyweight")).tag("bodyweight")
                    Text(weightUnitLabel("band")).tag("band")
                    Text(weightUnitLabel("min")).tag("min")
                }
            }

            Section {
                ForEach(Equipment.allCases, id: \.self) { item in
                    Toggle(isOn: Binding(
                        get: { selectedEquipment.contains(item) },
                        set: { on in
                            if on { selectedEquipment.insert(item) }
                            else { selectedEquipment.remove(item) }
                        }
                    )) {
                        Text(equipmentDisplayLabel(item))
                    }
                }
            } header: {
                Text("equipmentLabel", bundle: .module)
            }

            Section {
                TextField(String(localized: "notesOptional", bundle: .module), text: $notes, axis: .vertical)
                    .lineLimit(2...4)
            }

            if existingExercise != nil {
                Section {
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Text("deleteExercise", bundle: .module)
                    }
                }
            }
        }
        .navigationTitle(Text(isNew
            ? String(localized: "newExercise", bundle: .module)
            : String(localized: "editExercise", bundle: .module)))
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button { dismiss() } label: { Text("cancel", bundle: .module) }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button { Task { await save() } } label: { Text("save", bundle: .module) }
                    .disabled(name.isEmpty || isSaving)
            }
        }
        .confirmationDialog(
            String(localized: "deleteExerciseQuestion", bundle: .module),
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button(String(localized: "delete", bundle: .module), role: .destructive) {
                Task {
                    guard let id = existingExercise?.id else { return }
                    let ok = await workoutStore.perform("deleteExercise") {
                        try await workoutStore.deleteExercise(id: id)
                    }
                    if ok { dismiss() }
                }
            }
            Button(String(localized: "cancel", bundle: .module), role: .cancel) {}
        } message: {
            Text("deleteExerciseMessage", bundle: .module)
        }
        .alert(
            Text("error", bundle: .module),
            isPresented: Binding(
                get: { workoutStore.lastError != nil },
                set: { if !$0 { workoutStore.clearError() } }
            )
        ) {
            Button(String(localized: "ok", bundle: .module)) { workoutStore.clearError() }
        } message: {
            Text("errorSaveGeneric", bundle: .module)
        }
        .onAppear {
            if let e = existingExercise {
                name = e.name
                // Normalise stored spellings (Hebrew/English catalog text, legacy keys)
                // onto the picker's tags so seeded exercises show their selection.
                primaryMuscle = e.primaryMuscle.flatMap { MuscleGroup(legacy: $0)?.rawValue } ?? ""
                unit = Self.pickerUnit(e.unit)
                notes = e.notes ?? ""
                selectedEquipment = e.equipment
            }
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        let exercise = Exercise(
            id: existingExercise?.id ?? UUID().uuidString,
            name: name,
            primaryMuscle: primaryMuscle.isEmpty ? nil : primaryMuscle,
            unit: unit,
            notes: notes.isEmpty ? nil : notes,
            equipment: selectedEquipment
        )
        let ok = await workoutStore.perform("saveExercise") {
            if isNew {
                try await workoutStore.insertExercise(exercise)
            } else {
                try await workoutStore.updateExercise(exercise)
            }
        }
        if ok { dismiss() }
    }

    private static func pickerUnit(_ stored: String) -> String {
        switch ExerciseUnit(legacy: stored) {
        case .kg, nil:    "kg"
        case .bodyweight: "bodyweight"
        case .band:       "band"
        case .minutes:    "min"
        }
    }
}
