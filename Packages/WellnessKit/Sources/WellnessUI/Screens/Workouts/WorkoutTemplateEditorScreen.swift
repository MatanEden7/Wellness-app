import SwiftUI
import WellnessDomain
import WellnessModels
import WellnessServices
import WellnessStores

public struct WorkoutTemplateEditorScreen: View {
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    @Environment(ProfileFeatureStore.self) private var profileStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.proFeatures) private var proFeatures

    let editingTemplateId: String?

    @State private var name = ""
    @State private var notes = ""
    @State private var exercises: [TemplateExercise] = []
    @State private var showExercisePicker = false
    @State private var isSaving = false
    @State private var focusedExerciseId: String?
    /// The editor loads the stored template once; reloading on every appear (e.g. after
    /// a tab switch) would wipe unsaved edits (WO-7).
    @State private var hasLoaded = false
    @State private var existing: WorkoutTemplate?
    /// The row whose exercise is being swapped for a similar one (W-3).
    @State private var swappingRow: TemplateExercise?

    private var isNew: Bool { editingTemplateId == nil }

    /// "Why this plan" for a generated template, read from the rows as edited (W-4).
    private var rationale: PlanRationale? {
        guard let existing, let profile = profileStore.profile else { return nil }
        let split = WorkoutTemplateGenerator(profile: profile, language: .english)
            .split(allExercises: workoutStore.allExercises)
        return PlanRationale.forTemplate(existing, exercises: exercises, profile: profile, split: split)
    }

    public init(templateId: String? = nil) {
        self.editingTemplateId = templateId
    }

    public var body: some View {
        Form {
            Section {
                TextField(String(localized: "templateName", bundle: .module), text: $name)
                TextField(String(localized: "notesOptional", bundle: .module), text: $notes, axis: .vertical)
                    .lineLimit(2...4)
            }

            if let rationale {
                PlanRationaleSection(rationale: rationale)
            }

            // W-7: every adjustment smart progression made to this plan.
            if proFeatures.smartProgression, let id = editingTemplateId {
                let history = SmartProgressionStore().load().history(templateId: id)
                if !history.isEmpty {
                    Section {
                        NavigationLink {
                            PlanChangeHistoryScreen(changes: history)
                        } label: {
                            LabeledContent {
                                Text(verbatim: "\(history.count)")
                            } label: {
                                Label(String(localized: "planHistoryTitle", bundle: .module),
                                      systemImage: "clock.arrow.circlepath")
                            }
                        }
                        .accessibilityIdentifier("template.planHistory")
                    }
                }
            }

            Section {
                if exercises.isEmpty {
                    Text("templateNoExercisesAdded", bundle: .module)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach($exercises) { $te in
                        if te.isRest {
                            restRow(te: $te)
                        } else if focusedExerciseId == te.id {
                            focusedExerciseEditor(te: $te)
                        } else {
                            compactExerciseRow(te: te)
                                .contentShape(Rectangle())
                                .onTapGesture { focusedExerciseId = te.id }
                                .contextMenu {
                                    Button { swappingRow = te } label: {
                                        Label(String(localized: "swapExercise", bundle: .module),
                                              systemImage: "arrow.triangle.swap")
                                    }
                                }
                        }
                    }
                    .onDelete { indices in
                        exercises.remove(atOffsets: indices)
                        reindex()
                        focusedExerciseId = nil
                    }
                    .onMove { from, to in
                        exercises.move(fromOffsets: from, toOffset: to)
                        reindex()
                    }
                }

                Button {
                    showExercisePicker = true
                } label: {
                    Label(String(localized: "addExercise", bundle: .module), systemImage: "plus.circle")
                }

                Button {
                    let rest = TemplateExercise(
                        id: UUID().uuidString,
                        templateId: editingTemplateId ?? "",
                        exerciseId: "rest",
                        orderIndex: exercises.count,
                        defaultRestSeconds: 90,
                        isRest: true
                    )
                    exercises.append(rest)
                } label: {
                    Label(String(localized: "addRest", bundle: .module), systemImage: "pause.circle")
                }
            } header: {
                HStack {
                    Text("exercises", bundle: .module)
                    Spacer()
                    #if os(iOS)
                    if !exercises.isEmpty {
                        EditButton()
                            .font(.subheadline)
                            .textCase(nil)
                            .frame(minHeight: 44)
                    }
                    #endif
                }
            }
        }
        .navigationTitle(Text(isNew
            ? String(localized: "newTemplate", bundle: .module)
            : String(localized: "editTemplate", bundle: .module)))
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    Task { await save() }
                } label: {
                    Text("save", bundle: .module)
                }
                .disabled(name.isEmpty || isSaving)
            }
        }
        .sheet(isPresented: $showExercisePicker) {
            NavigationStack {
                TemplateExerciseAdder(templateId: editingTemplateId ?? "") { te in
                    exercises.append(te)
                    reindex()
                }
            }
        }
        .sheet(item: $swappingRow) { row in
            if let original = workoutStore.exercise(byId: row.exerciseId) {
                NavigationStack {
                    ExerciseSwapSheet(
                        original: original,
                        excluding: Set(exercises.filter { !$0.isRest }.map(\.exerciseId)),
                        offersPlanChange: false
                    ) { replacement, _ in
                        guard let i = exercises.firstIndex(where: { $0.id == row.id }) else { return }
                        exercises[i] = ExerciseSwap.swapped(exercises[i], to: replacement, profile: profileStore.profile)
                    }
                }
            }
        }
        .task {
            await workoutStore.loadExercises()
            guard !hasLoaded else { return }
            hasLoaded = true
            if let id = editingTemplateId,
               let template = workoutStore.templates.first(where: { $0.id == id }) {
                existing = template
                name = template.name
                notes = template.notes ?? ""
                exercises = template.exercises.sorted { $0.orderIndex < $1.orderIndex }
            }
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
    }

    // MARK: - Compact row (read-only, tap to expand)

    @ViewBuilder
    private func compactExerciseRow(te: TemplateExercise) -> some View {
        let exerciseName = workoutStore.exercise(byId: te.exerciseId)?.name
            ?? String(localized: "unknownExercise", bundle: .module)
        let unit = workoutStore.exercise(byId: te.exerciseId)?.unit ?? "kg"

        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(exerciseName)
                    .font(.subheadline.bold())
                HStack(spacing: 10) {
                    Label("\(te.defaultSets) × \(te.defaultReps ?? 10)", systemImage: "arrow.triangle.2.circlepath")
                    if let w = te.defaultWeight {
                        Label("\(formatWeight(w)) \(weightUnitLabel(unit))", systemImage: "scalemass")
                    }
                    if let r = te.defaultRestSeconds, r > 0 {
                        Label(withUnit(r, key: "secondsAbbrev"), systemImage: "timer")
                    } else {
                        Label(String(localized: "noRest", bundle: .module), systemImage: "timer")
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.down")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 2)
    }

    // MARK: - Focused editor (expanded, editable)

    @ViewBuilder
    private func focusedExerciseEditor(te: Binding<TemplateExercise>) -> some View {
        let exerciseName = workoutStore.exercise(byId: te.wrappedValue.exerciseId)?.name
            ?? String(localized: "unknownExercise", bundle: .module)
        let unit = workoutStore.exercise(byId: te.wrappedValue.exerciseId)?.unit ?? "kg"

        VStack(spacing: 0) {
            HStack {
                Text(exerciseName)
                    .font(.subheadline.bold())
                Spacer()
                if workoutStore.exercise(byId: te.wrappedValue.exerciseId) != nil {
                    Button {
                        swappingRow = te.wrappedValue
                    } label: {
                        Label(String(localized: "swapExercise", bundle: .module), systemImage: "arrow.triangle.swap")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                Button {
                    focusedExerciseId = nil
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 10)

            VStack(spacing: 10) {
                HStack {
                    Text("sets", bundle: .module).font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    Stepper(value: te.defaultSets, in: 1...10) {
                        Text("\(te.wrappedValue.defaultSets)")
                            .font(.body.monospacedDigit().bold())
                    }
                }

                HStack {
                    Text("reps", bundle: .module).font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    Stepper(value: Binding(
                        get: { te.wrappedValue.defaultReps ?? 10 },
                        set: { te.wrappedValue.defaultReps = $0 }
                    ), in: 1...100) {
                        Text("\(te.wrappedValue.defaultReps ?? 10)")
                            .font(.body.monospacedDigit().bold())
                    }
                }

                if ExerciseUnit(legacy: unit)?.isLoaded ?? true {
                HStack {
                    Text("weight", bundle: .module).font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    TextField("0", value: Binding(
                        get: { te.wrappedValue.defaultWeight ?? 0 },
                        set: { te.wrappedValue.defaultWeight = $0 > 0 ? $0 : nil }
                    ), format: .number)
                    .font(.body.monospacedDigit().bold())
                    .frame(width: 60)
                    .multilineTextAlignment(.trailing)
                    .textFieldStyle(.roundedBorder)
                    #if os(iOS)
                    .keyboardType(.decimalPad)
                    #endif
                    Text(weightUnitLabel(unit))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                }

                HStack {
                    Text("restSeconds", bundle: .module).font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    let restVal = te.wrappedValue.defaultRestSeconds ?? 0
                    Stepper(value: Binding(
                        get: { te.wrappedValue.defaultRestSeconds ?? 0 },
                        set: { te.wrappedValue.defaultRestSeconds = $0 }
                    ), in: 0...300, step: 15) {
                        if restVal == 0 {
                            Text("off", bundle: .module)
                                .font(.body.bold())
                                .foregroundStyle(.secondary)
                        } else {
                            Text(withUnit(restVal, key: "secondsAbbrev"))
                                .font(.body.monospacedDigit().bold())
                        }
                    }
                }
            }
        }
        .padding(.vertical, 6)
        .listRowBackground(Color.accentColor.opacity(0.08))
    }

    // MARK: - Rest row (inline editable)

    @ViewBuilder
    private func restRow(te: Binding<TemplateExercise>) -> some View {
        let restVal = te.wrappedValue.defaultRestSeconds ?? 0
        HStack {
            Image(systemName: "pause.circle")
                .foregroundStyle(restVal > 0 ? .orange : .secondary)
            Text("rest", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(restVal > 0 ? .primary : .secondary)
            Spacer()
            // The value beside the stepper: `.labelsHidden()` hides a Stepper's own
            // label, which used to leave the rest length invisible.
            Group {
                if restVal == 0 {
                    Text("off", bundle: .module)
                        .font(.subheadline.bold())
                        .foregroundStyle(.secondary)
                } else {
                    Text(withUnit(restVal, key: "secondsAbbrev"))
                        .font(.subheadline.monospacedDigit())
                }
            }
            Stepper(value: Binding(
                get: { te.wrappedValue.defaultRestSeconds ?? 0 },
                set: { te.wrappedValue.defaultRestSeconds = $0 }
            ), in: 0...600, step: 15) {
                Text("rest", bundle: .module)
            }
            .labelsHidden()
        }
    }

    // MARK: - Helpers

    private func reindex() {
        for i in exercises.indices {
            exercises[i].orderIndex = i
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        let templateId = editingTemplateId ?? UUID().uuidString
        let updatedExercises = exercises.map { ex in
            var copy = ex
            copy.templateId = templateId
            return copy
        }
        let template = WorkoutTemplate(
            id: templateId, name: name,
            notes: notes.isEmpty ? nil : notes,
            origin: .user,
            customRest: existing?.customRest ?? false,
            isFavorite: existing?.isFavorite ?? false,
            exercises: updatedExercises
        )
        let ok = await workoutStore.perform("saveTemplate") {
            if isNew {
                try await workoutStore.insertTemplate(template)
            } else {
                try await workoutStore.updateTemplate(template)
            }
        }
        if ok { dismiss() }
    }
}

private struct TemplateExerciseAdder: View {
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    @Environment(\.dismiss) private var dismiss

    let templateId: String
    let onAdd: (TemplateExercise) -> Void

    @State private var searchText = ""
    @State private var selectedExercise: Exercise?
    @State private var sets = 3
    @State private var reps = 10
    @State private var weight: Double = 0
    @State private var restSeconds = 90

    var body: some View {
        Group {
            if let exercise = selectedExercise {
                prescriptionForm(exercise)
            } else {
                exerciseList
            }
        }
        .navigationTitle(Text("addExercise", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button {
                    dismiss()
                } label: {
                    Text("cancel", bundle: .module)
                }
            }
        }
    }

    private var exerciseList: some View {
        List {
            ForEach(filteredExercises) { exercise in
                Button {
                    selectedExercise = exercise
                } label: {
                    ExerciseRow(exercise: exercise)
                }
                .tint(.primary)
            }
        }
        .searchable(text: $searchText, prompt: Text("searchExercises", bundle: .module))
    }

    @ViewBuilder
    private func prescriptionForm(_ exercise: Exercise) -> some View {
        Form {
            Section {
                Text(exercise.name).font(.headline)
            }
            Section {
                Stepper(value: $sets, in: 1...10) {
                    HStack {
                        Text("sets", bundle: .module)
                        Spacer()
                        Text("\(sets)").foregroundStyle(.secondary)
                    }
                }
                Stepper(value: $reps, in: 1...100) {
                    HStack {
                        Text("reps", bundle: .module)
                        Spacer()
                        Text("\(reps)").foregroundStyle(.secondary)
                    }
                }
                if ExerciseUnit(legacy: exercise.unit)?.isLoaded ?? true {
                    HStack {
                        Text("weight", bundle: .module)
                        Spacer()
                        TextField("0", value: $weight, format: .number)
                            .frame(width: 80)
                            .multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                        Text(weightUnitLabel(exercise.unit))
                            .foregroundStyle(.secondary)
                    }
                }
                Stepper(value: $restSeconds, in: 30...300, step: 15) {
                    HStack {
                        Text("restSeconds", bundle: .module)
                        Spacer()
                        Text(withUnit(restSeconds, key: "secondsAbbrev"))
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("defaults", bundle: .module)
            }
            Section {
                Button {
                    let te = TemplateExercise(
                        id: UUID().uuidString,
                        templateId: templateId,
                        exerciseId: exercise.id,
                        orderIndex: 0,
                        defaultSets: sets,
                        defaultReps: reps,
                        defaultWeight: weight > 0 ? weight : nil,
                        defaultRestSeconds: restSeconds
                    )
                    onAdd(te)
                    dismiss()
                } label: {
                    Text("add", bundle: .module)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button { selectedExercise = nil } label: {
                    Label(String(localized: "back", bundle: .module), systemImage: "chevron.backward")
                }
            }
        }
    }

    private var filteredExercises: [Exercise] {
        guard !searchText.isEmpty else { return workoutStore.allExercises }
        let query = searchText.lowercased()
        return workoutStore.allExercises.filter { $0.name.lowercased().contains(query) }
    }
}
