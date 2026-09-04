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
                    ForEach(muscleGroups, id: \.self) { muscle in
                        Text(muscleLabel(muscle)).tag(muscle)
                    }
                }
                Picker(String(localized: "weightUnit", bundle: .module), selection: $unit) {
                    Text("kg", bundle: .module).tag("kg")
                    Text("lbs", bundle: .module).tag("lbs")
                    Text("bodyweight", bundle: .module).tag("bodyweight")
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
                        Task {
                            if let id = existingExercise?.id {
                                try? await workoutStore.deleteExercise(id: id)
                            }
                            dismiss()
                        }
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
        .onAppear {
            if let e = existingExercise {
                name = e.name
                primaryMuscle = e.primaryMuscle ?? ""
                unit = e.unit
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
        if isNew {
            try? await workoutStore.insertExercise(exercise)
        } else {
            try? await workoutStore.updateExercise(exercise)
        }
        dismiss()
    }

    private let muscleGroups = [
        "chest", "back", "shoulders", "biceps", "triceps",
        "quadriceps", "hamstrings", "glutes", "calves",
        "abs", "forearms", "traps",
    ]

}
