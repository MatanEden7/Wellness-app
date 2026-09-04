import SwiftUI
import WellnessModels
import WellnessStores
import WellnessDomain

struct EventSchedulingSheet: View {
    @Environment(CalendarFeatureStore.self) private var calendarStore
    @Environment(MealFeatureStore.self) private var mealStore
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    @Environment(\.dismiss) private var dismiss

    let existingEvent: ScheduledEvent?
    let preselectedDate: Date

    @State private var title = ""
    @State private var type: EventType = .workout
    @State private var scheduledAt: Date = .now
    @State private var recurrenceType: RecurrenceType = .none
    @State private var recurrenceDays: Set<Int> = []
    @State private var notes = ""
    @State private var isSaving = false

    @State private var selectedMealTemplateId: String?
    @State private var selectedWorkoutTemplateId: String?
    @State private var templateItems: [MealTemplateItem] = []
    @State private var workoutExercises: [TemplateExercise] = []
    @State private var showFoodSelector = false
    @State private var showExercisePicker = false
    @State private var showWorkoutDetails = false

    private var isNew: Bool { existingEvent == nil }

    init(event: ScheduledEvent? = nil, date: Date = .now) {
        self.existingEvent = event
        self.preselectedDate = date
    }

    var body: some View {
        Form {
            Section {
                TextField(String(localized: "eventTitle", bundle: .module), text: $title)
                Picker(String(localized: "type", bundle: .module), selection: $type) {
                    Label(String(localized: "workout", bundle: .module), systemImage: "dumbbell").tag(EventType.workout)
                    Label(String(localized: "meal", bundle: .module), systemImage: "fork.knife").tag(EventType.meal)
                    Label(String(localized: "sleep", bundle: .module), systemImage: "moon.zzz").tag(EventType.sleep)
                }
            }

            templateSection

            if type == .workout && !workoutExercises.isEmpty {
                workoutExercisesSection
            }

            if type == .meal && !templateItems.isEmpty {
                foodsSection
            }

            Section {
                DatePicker(String(localized: "dateAndTime", bundle: .module), selection: $scheduledAt)
            }

            Section {
                Picker(String(localized: "repeat", bundle: .module), selection: $recurrenceType) {
                    Text("none", bundle: .module).tag(RecurrenceType.none)
                    Text("daily", bundle: .module).tag(RecurrenceType.daily)
                    Text("weekly", bundle: .module).tag(RecurrenceType.weekly)
                    Text("monthly", bundle: .module).tag(RecurrenceType.monthly)
                }

                if recurrenceType == .weekly {
                    weekdayPicker
                }
            } header: {
                Text("recurrence", bundle: .module)
            }

            Section {
                TextField(String(localized: "notesOptional", bundle: .module), text: $notes, axis: .vertical)
                    .lineLimit(2...4)
            }

            if let existing = existingEvent {
                Section {
                    Button(role: .destructive) {
                        Task {
                            try? await calendarStore.deleteEvent(id: existing.id)
                            dismiss()
                        }
                    } label: {
                        Text("deleteEvent", bundle: .module)
                    }
                }
            }
        }
        .navigationTitle(Text(isNew
            ? String(localized: "newEvent", bundle: .module)
            : String(localized: "editEvent", bundle: .module)))
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button { dismiss() } label: { Text("cancel", bundle: .module) }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button { Task { await save() } } label: { Text("save", bundle: .module) }
                    .disabled(title.isEmpty || isSaving)
            }
        }
        .sheet(isPresented: $showFoodSelector) {
            NavigationStack {
                FoodSelectorSheet { mealItem in
                    let templateItem = MealTemplateItem(
                        id: UUID().uuidString,
                        templateId: selectedMealTemplateId ?? "",
                        foodId: mealItem.foodId,
                        amount: mealItem.amount
                    )
                    templateItems.append(templateItem)
                }
            }
        }
        .sheet(isPresented: $showExercisePicker) {
            NavigationStack {
                EventExerciseAdder { te in
                    var copy = te
                    copy.orderIndex = workoutExercises.count
                    workoutExercises.append(copy)
                }
            }
        }
        .onAppear {
            if let e = existingEvent {
                title = e.title
                type = e.type
                scheduledAt = e.scheduledAt
                recurrenceType = e.recurrenceType
                recurrenceDays = Set(e.recurrenceDays)
                notes = e.description ?? ""
                selectedMealTemplateId = e.type == .meal ? e.templateId : nil
                selectedWorkoutTemplateId = e.type == .workout ? e.templateId : nil
            } else {
                scheduledAt = preselectedDate
            }
        }
        .task {
            await mealStore.loadFoods()
            await mealStore.loadTemplates()
            await workoutStore.load()
            await workoutStore.loadExercises()
            if let templateId = existingEvent?.templateId {
                if existingEvent?.type == .meal {
                    await loadTemplateItems(templateId)
                } else if existingEvent?.type == .workout {
                    loadWorkoutExercises(templateId)
                }
            }
        }
    }

    // MARK: - Template Section

    @ViewBuilder
    private var templateSection: some View {
        switch type {
        case .workout:
            if !workoutStore.templates.isEmpty {
                Section {
                    Picker(String(localized: "workoutTemplate", bundle: .module), selection: $selectedWorkoutTemplateId) {
                        Text("none", bundle: .module).tag(nil as String?)
                        ForEach(workoutStore.templates) { template in
                            Text(template.name).tag(template.id as String?)
                        }
                    }
                    .onChange(of: selectedWorkoutTemplateId) { _, newId in
                        if let id = newId,
                           let template = workoutStore.templates.first(where: { $0.id == id }) {
                            if title.isEmpty { title = template.name }
                            workoutExercises = template.exercises.sorted { $0.orderIndex < $1.orderIndex }
                            showWorkoutDetails = true
                        } else {
                            workoutExercises = []
                            showWorkoutDetails = false
                        }
                    }
                } header: {
                    Text("selectTemplate", bundle: .module)
                }
            }
        case .meal:
            if !mealStore.mealTemplates.isEmpty {
                Section {
                    Picker(String(localized: "mealTemplate", bundle: .module), selection: $selectedMealTemplateId) {
                        Text("none", bundle: .module).tag(nil as String?)
                        ForEach(mealStore.mealTemplates) { template in
                            Text(template.name).tag(template.id as String?)
                        }
                    }
                    .onChange(of: selectedMealTemplateId) { _, newId in
                        if let id = newId,
                           let template = mealStore.mealTemplates.first(where: { $0.id == id }) {
                            if title.isEmpty { title = template.name }
                            templateItems = template.items
                        } else {
                            templateItems = []
                        }
                    }
                } header: {
                    Text("selectTemplate", bundle: .module)
                }
            }
        case .sleep:
            EmptyView()
        }
    }

    @State private var focusedExerciseId: String?

    // MARK: - Workout Exercises (tap to edit)

    @ViewBuilder
    private var workoutExercisesSection: some View {
        let exerciseCount = workoutExercises.filter { !$0.isRest }.count

        Section {
            DisclosureGroup(isExpanded: $showWorkoutDetails) {
                ForEach($workoutExercises) { $te in
                    if te.isRest {
                        restRow(te: $te)
                    } else if focusedExerciseId == te.id {
                        focusedExerciseEditor(te: $te)
                    } else {
                        compactExerciseRow(te: te)
                            .contentShape(Rectangle())
                            .onTapGesture { focusedExerciseId = te.id }
                    }
                }
                .onDelete { indices in
                    workoutExercises.remove(atOffsets: indices)
                    reindexExercises()
                    focusedExerciseId = nil
                }
                .onMove { from, to in
                    workoutExercises.move(fromOffsets: from, toOffset: to)
                    reindexExercises()
                }

                Button {
                    showExercisePicker = true
                } label: {
                    Label(String(localized: "addExercise", bundle: .module), systemImage: "plus.circle")
                }

                Button {
                    let rest = TemplateExercise(
                        id: UUID().uuidString,
                        templateId: selectedWorkoutTemplateId ?? "",
                        exerciseId: "rest",
                        orderIndex: workoutExercises.count,
                        defaultRestSeconds: 90,
                        isRest: true
                    )
                    workoutExercises.append(rest)
                } label: {
                    Label(String(localized: "addRest", bundle: .module), systemImage: "pause.circle")
                }
            } label: {
                HStack {
                    Image(systemName: "figure.strengthtraining.traditional")
                        .foregroundStyle(.blue)
                    Text("\(exerciseCount) \(String(localized: "exercises", bundle: .module))")
                        .font(.subheadline)
                    Spacer()
                    #if os(iOS)
                    EditButton()
                        .font(.caption)
                    #endif
                }
            }
        }
    }

    // MARK: Compact row (read-only, tap to expand)

    @ViewBuilder
    private func compactExerciseRow(te: TemplateExercise) -> some View {
        let exerciseName = workoutStore.exercise(byId: te.exerciseId)?.name
            ?? String(localized: "unknownExercise", bundle: .module)

        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(exerciseName)
                    .font(.subheadline.bold())
                HStack(spacing: 10) {
                    Label("\(te.defaultSets) × \(te.defaultReps ?? 10)", systemImage: "arrow.triangle.2.circlepath")
                    if let w = te.defaultWeight {
                        Label("\(String(format: "%.0f", w)) \(String(localized: "kg", bundle: .module))", systemImage: "scalemass")
                    }
                    if let r = te.defaultRestSeconds, r > 0 {
                        Label("\(r)\(String(localized: "secondsAbbrev", bundle: .module))", systemImage: "timer")
                    } else {
                        Label(String(localized: "noRest", bundle: .module), systemImage: "timer")
                            .foregroundStyle(.tertiary)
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

    // MARK: Focused editor (expanded, editable)

    @ViewBuilder
    private func focusedExerciseEditor(te: Binding<TemplateExercise>) -> some View {
        let exerciseName = workoutStore.exercise(byId: te.wrappedValue.exerciseId)?.name
            ?? String(localized: "unknownExercise", bundle: .module)

        VStack(spacing: 0) {
            HStack {
                Text(exerciseName)
                    .font(.subheadline.bold())
                Spacer()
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
                    Text(String(localized: "kg", bundle: .module))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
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
                            Text("\(restVal)\(String(localized: "secondsAbbrev", bundle: .module))")
                                .font(.body.monospacedDigit().bold())
                        }
                    }
                }
            }
        }
        .padding(.vertical, 6)
        .listRowBackground(Color.accentColor.opacity(0.08))
    }

    // MARK: Rest row (inline editable)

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
            Stepper(value: Binding(
                get: { te.wrappedValue.defaultRestSeconds ?? 0 },
                set: { te.wrappedValue.defaultRestSeconds = $0 }
            ), in: 0...600, step: 15) {
                if restVal == 0 {
                    Text("off", bundle: .module)
                        .font(.subheadline.bold())
                        .foregroundStyle(.secondary)
                } else {
                    Text("\(restVal)\(String(localized: "secondsAbbrev", bundle: .module))")
                        .font(.subheadline.monospacedDigit())
                }
            }
            .labelsHidden()
        }
    }

    private func reindexExercises() {
        for i in workoutExercises.indices {
            workoutExercises[i].orderIndex = i
        }
    }

    private func loadWorkoutExercises(_ templateId: String) {
        if let template = workoutStore.templates.first(where: { $0.id == templateId }) {
            workoutExercises = template.exercises.sorted { $0.orderIndex < $1.orderIndex }
            showWorkoutDetails = true
        }
    }

    // MARK: - Weekday Picker

    private var weekdayPicker: some View {
        let symbols = Calendar.current.veryShortWeekdaySymbols
        return HStack(spacing: 6) {
            ForEach(0..<7) { day in
                Button {
                    if recurrenceDays.contains(day) {
                        recurrenceDays.remove(day)
                    } else {
                        recurrenceDays.insert(day)
                    }
                } label: {
                    Text(symbols[day])
                        .font(.caption2)
                        .frame(width: 36, height: 36)
                        .background(
                            recurrenceDays.contains(day)
                            ? Color.accentColor : Color.secondary.opacity(0.2)
                        )
                        .foregroundStyle(recurrenceDays.contains(day) ? .white : .primary)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    @State private var focusedFoodId: String?

    // MARK: - Foods Section (tap to edit)

    @ViewBuilder
    private var foodsSection: some View {
        Section {
            let totals = computeTotals()
            NutritionSummaryRow(
                kcal: totals.kcal,
                protein: totals.protein,
                carbs: totals.carbs,
                fat: totals.fat
            )

            ForEach($templateItems) { $item in
                if let food = mealStore.food(byId: item.foodId) {
                    if focusedFoodId == item.id {
                        focusedFoodEditor(item: $item, food: food)
                    } else {
                        compactFoodRow(item: item, food: food)
                            .contentShape(Rectangle())
                            .onTapGesture { focusedFoodId = item.id }
                    }
                } else {
                    Text(item.foodId)
                        .foregroundStyle(.secondary)
                }
            }
            .onDelete { indices in
                templateItems.remove(atOffsets: indices)
                focusedFoodId = nil
            }

            Button {
                showFoodSelector = true
            } label: {
                Label(String(localized: "addFood", bundle: .module), systemImage: "plus.circle")
            }
        } header: {
            Text("foods", bundle: .module)
        }
    }

    // MARK: Compact food row (read-only, tap to expand)

    @ViewBuilder
    private func compactFoodRow(item: MealTemplateItem, food: FoodItem) -> some View {
        let macros = FoodNutritionMath.computeMacros(food, storedQuantity: item.amount)
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(food.name)
                    .font(.subheadline.bold())
                HStack(spacing: 8) {
                    Text(FoodNutritionMath.formatAmountLine(food, storedQuantity: item.amount))
                    Text("•")
                    Text("\(gramsValue(Int(macros.protein))) \(String(localized: "macroP", bundle: .module))")
                    Text("\(gramsValue(Int(macros.carbs))) \(String(localized: "macroC", bundle: .module))")
                    Text("\(gramsValue(Int(macros.fat))) \(String(localized: "macroF", bundle: .module))")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(Int(macros.kcal))")
                    .font(.subheadline.monospacedDigit().bold())
                Text(String(localized: "kcal", bundle: .module))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Image(systemName: "chevron.down")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 2)
    }

    // MARK: Focused food editor (expanded, editable)

    @ViewBuilder
    private func focusedFoodEditor(item: Binding<MealTemplateItem>, food: FoodItem) -> some View {
        let displayAmount = FoodNutritionMath.displayQuantity(food, storedQuantity: item.wrappedValue.amount)
        let macros = FoodNutritionMath.computeMacros(food, storedQuantity: item.wrappedValue.amount)
        let unitLabel = FoodNutritionMath.displayUnitLabel(food)

        VStack(spacing: 0) {
            HStack {
                Text(food.name)
                    .font(.subheadline.bold())
                Spacer()
                Button {
                    focusedFoodId = nil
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
                    Text("amount", bundle: .module).font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    TextField("100", value: Binding(
                        get: { displayAmount },
                        set: { newDisplay in
                            item.wrappedValue.amount = FoodNutritionMath.storedQuantity(food, displayQuantity: newDisplay)
                        }
                    ), format: .number)
                    .font(.body.monospacedDigit().bold())
                    .frame(width: 70)
                    .multilineTextAlignment(.trailing)
                    .textFieldStyle(.roundedBorder)
                    #if os(iOS)
                    .keyboardType(.decimalPad)
                    #endif
                    Text(unitLabel)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 16) {
                    macroColumn(label: "kcal", value: "\(Int(macros.kcal))", color: .orange)
                    macroColumn(label: "macroP", value: gramsValue(Int(macros.protein)), color: .blue)
                    macroColumn(label: "macroC", value: gramsValue(Int(macros.carbs)), color: .green)
                    macroColumn(label: "macroF", value: gramsValue(Int(macros.fat)), color: .yellow)
                }
            }
        }
        .padding(.vertical, 6)
        .listRowBackground(Color.accentColor.opacity(0.08))
    }

    @ViewBuilder
    private func macroColumn(label: LocalizedStringKey, value: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.caption.monospacedDigit().bold())
                .foregroundStyle(color)
            Text(label, bundle: .module)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Data

    private func loadTemplateItems(_ templateId: String) async {
        if let template = mealStore.mealTemplates.first(where: { $0.id == templateId }) {
            templateItems = template.items
        }
    }

    private func computeTotals() -> (kcal: Double, protein: Double, carbs: Double, fat: Double) {
        var kcal = 0.0, protein = 0.0, carbs = 0.0, fat = 0.0
        for item in templateItems {
            if let food = mealStore.food(byId: item.foodId) {
                let m = FoodNutritionMath.computeMacros(food, storedQuantity: item.amount)
                kcal += m.kcal; protein += m.protein; carbs += m.carbs; fat += m.fat
            }
        }
        return (kcal, protein, carbs, fat)
    }

    // MARK: - Actions

    private func save() async {
        isSaving = true
        defer { isSaving = false }

        let templateId: String?
        switch type {
        case .meal:   templateId = selectedMealTemplateId
        case .workout: templateId = selectedWorkoutTemplateId
        default:      templateId = existingEvent?.templateId
        }

        if type == .workout, let tId = templateId, !workoutExercises.isEmpty {
            let updatedExercises = workoutExercises.map { ex in
                var copy = ex
                copy.templateId = tId
                return copy
            }
            let existingTemplate = workoutStore.templates.first { $0.id == tId }
            let template = WorkoutTemplate(
                id: tId,
                name: existingTemplate?.name ?? title,
                notes: existingTemplate?.notes,
                origin: existingTemplate?.origin ?? .user,
                exercises: updatedExercises
            )
            try? await workoutStore.updateTemplate(template)
        }

        let event = ScheduledEvent(
            id: existingEvent?.id ?? UUID().uuidString,
            title: title,
            description: notes.isEmpty ? nil : notes,
            type: type,
            scheduledAt: scheduledAt,
            status: existingEvent?.status ?? .planned,
            recurrenceType: recurrenceType,
            recurrenceDays: Array(recurrenceDays).sorted(),
            templateId: templateId
        )
        if isNew {
            try? await calendarStore.addEvent(event)
        } else {
            try? await calendarStore.updateEvent(event)
        }
        dismiss()
    }
}

// MARK: - Exercise Adder (for adding new exercises to the event)

private struct EventExerciseAdder: View {
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    @Environment(\.dismiss) private var dismiss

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
                Button { dismiss() } label: { Text("cancel", bundle: .module) }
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
                Stepper(value: $restSeconds, in: 30...300, step: 15) {
                    HStack {
                        Text("restSeconds", bundle: .module)
                        Spacer()
                        Text("\(restSeconds)\(String(localized: "secondsAbbrev", bundle: .module))").foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("defaults", bundle: .module)
            }
            Section {
                Button {
                    let te = TemplateExercise(
                        id: UUID().uuidString,
                        templateId: "",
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
