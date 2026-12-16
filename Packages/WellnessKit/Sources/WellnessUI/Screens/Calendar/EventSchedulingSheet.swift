import SwiftUI
import WellnessModels
import WellnessStores
import WellnessDomain

struct EventSchedulingSheet: View {
    @Environment(\.locale) private var locale
    @Environment(\.wellnessTheme) private var theme
    @Environment(CalendarFeatureStore.self) private var calendarStore
    @Environment(MealFeatureStore.self) private var mealStore
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.homeNow) private var now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let existingEvent: ScheduledEvent?
    let preselectedDate: Date
    /// The day the event was opened from, so "delete this occurrence" targets
    /// that day rather than the series' first one.
    let occurrenceDate: Date

    @State private var title = ""
    @State private var type: EventType = .workout
    @State private var scheduledAt: Date = .now
    @State private var recurrenceType: RecurrenceType = .none
    @State private var recurrenceDays: Set<Int> = []
    @State private var notes = ""
    @State private var isSaving = false
    @State private var customInterval = 2
    @State private var endsOn = false
    @State private var repeatUntil: Date = .distantFuture
    @State private var showDeleteChoice = false
    @State private var showSaveScope = false
    @State private var saveError: String?

    @State private var selectedMealTemplateId: String?
    @State private var selectedWorkoutTemplateId: String?
    @State private var templateItems: [MealTemplateItem] = []
    @State private var workoutExercises: [TemplateExercise] = []
    @State private var showFoodSelector = false
    @State private var showExercisePicker = false
    @State private var showWorkoutDetails = false

    private var isNew: Bool { existingEvent == nil }
    /// A hidden area's type is not offered for a new event (L14); an existing
    /// event keeps its own.
    @Environment(\.areaChoices) private var areas

    private func offers(_ t: EventType) -> Bool { areas.shows(AppArea(t)) || existingEvent?.type == t }

    init(event: ScheduledEvent? = nil, date: Date = .now, occurrenceDate: Date? = nil) {
        self.existingEvent = event
        self.preselectedDate = date
        self.occurrenceDate = occurrenceDate ?? event?.scheduledAt ?? date
    }

    var body: some View {
        Form {
            Section {
                TextField(String(localized: "eventTitle", bundle: .module), text: $title)
                Picker(String(localized: "type", bundle: .module), selection: $type) {
                    if offers(.workout) {
                        Label(String(localized: "workout", bundle: .module), systemImage: "dumbbell").tag(EventType.workout)
                    }
                    if offers(.meal) {
                        Label(String(localized: "meal", bundle: .module), systemImage: "fork.knife").tag(EventType.meal)
                    }
                    if offers(.sleep) {
                        Label(String(localized: "sleep", bundle: .module), systemImage: "moon.zzz").tag(EventType.sleep)
                    }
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
                DatePicker(String(localized: "eventDate", bundle: .module), selection: $scheduledAt,
                           displayedComponents: .date)
                DatePicker(String(localized: "eventTime", bundle: .module), selection: $scheduledAt,
                           displayedComponents: .hourAndMinute)
            } footer: {
                nearbyNote
            }
            .environment(\.calendar, pickerCalendar)

            Section {
                Picker(String(localized: "repeat", bundle: .module), selection: $recurrenceType) {
                    Text("none", bundle: .module).tag(RecurrenceType.none)
                    Text("daily", bundle: .module).tag(RecurrenceType.daily)
                    Text("weekly", bundle: .module).tag(RecurrenceType.weekly)
                    Text("monthly", bundle: .module).tag(RecurrenceType.monthly)
                    Text("custom", bundle: .module).tag(RecurrenceType.custom)
                }

                if recurrenceType == .weekly {
                    weekdayPicker
                }

                if recurrenceType == .custom {
                    Stepper(value: $customInterval, in: 1...365) {
                        Text("everyNDays \(customInterval)", bundle: .module)
                    }
                }

                if recurrenceType != .none {
                    Toggle(String(localized: "eventRepeatEnds", bundle: .module),
                           isOn: $endsOn.animation(reduceMotion ? nil : .default))
                    if endsOn {
                        DatePicker(String(localized: "eventRepeatUntil", bundle: .module), selection: $repeatUntil,
                                   displayedComponents: .date)
                            .environment(\.calendar, pickerCalendar)
                    }
                }
            } header: {
                Text("recurrence", bundle: .module)
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: recurrenceSentence)
                        .accessibilityIdentifier("event.recurrence.sentence")
                    if problems.contains(.endBeforeStart) {
                        Label(String(localized: "eventEndBeforeStart", bundle: .module),
                              systemImage: "exclamationmark.circle")
                            .foregroundStyle(.red)
                    }
                }
            }

            Section {
                TextField(String(localized: "notesOptional", bundle: .module), text: $notes, axis: .vertical)
                    .lineLimit(2...4)
            }

            if let existing = existingEvent {
                Section {
                    Button(role: .destructive) {
                        if existing.recurrenceType == .none {
                            deleteEvent(existing, scope: .series)
                        } else {
                            showDeleteChoice = true
                        }
                    } label: {
                        Text("deleteEvent", bundle: .module)
                    }
                    .confirmationDialog(
                        Text("deleteRecurringEventTitle", bundle: .module),
                        isPresented: $showDeleteChoice, titleVisibility: .visible
                    ) {
                        Button(role: .destructive) {
                            deleteEvent(existing, scope: .occurrence)
                        } label: { Text("deleteThisOccurrence", bundle: .module) }
                        Button(role: .destructive) {
                            deleteEvent(existing, scope: .series)
                        } label: { Text("deleteWholeSeries", bundle: .module) }
                        Button(role: .cancel) {} label: { Text("cancel", bundle: .module) }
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
                Button {
                    if asksSaveScope { showSaveScope = true } else { Task { await save(scope: .series) } }
                } label: { Text("save", bundle: .module) }
                    .disabled(!problems.isEmpty || isSaving)
                    .accessibilityHint(problems.contains(.emptyTitle)
                        ? Text("eventTitleNeeded", bundle: .module) : Text(verbatim: ""))
            }
        }
        .confirmationDialog(
            Text("editRecurringEventTitle", bundle: .module),
            isPresented: $showSaveScope, titleVisibility: .visible
        ) {
            Button { Task { await save(scope: .occurrence) } } label: { Text("editFromThisDayOn", bundle: .module) }
            Button { Task { await save(scope: .series) } } label: { Text("editAllDays", bundle: .module) }
            Button(role: .cancel) {} label: { Text("cancel", bundle: .module) }
        }
        .alert(
            Text("saveFailedTitle", bundle: .module),
            isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })
        ) {
            Button { saveError = nil } label: { Text("ok", bundle: .module) }
        } message: {
            Text(saveError ?? "")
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
                // A repeating event opened from a later day shows that day, at the
                // series' time (CAL-22): editing it then splits from there.
                scheduledAt = e.recurrenceType == .none ? e.scheduledAt
                    : Self.sameTime(as: e.scheduledAt, on: occurrenceDate)
                recurrenceType = e.recurrenceType
                recurrenceDays = Set(e.recurrenceDays)
                customInterval = e.customInterval ?? 2
                endsOn = e.recurrenceEndDate != nil
                repeatUntil = e.recurrenceEndDate ?? Self.monthLater(scheduledAt)
                notes = e.description ?? ""
                selectedMealTemplateId = e.type == .meal ? e.templateId : nil
                selectedWorkoutTemplateId = e.type == .workout ? e.templateId : nil
            } else {
                scheduledAt = EventDraftRules.defaultStart(on: preselectedDate, now: now())
                repeatUntil = Self.monthLater(scheduledAt)
                type = [EventType.workout, .meal, .sleep].first(where: offers) ?? .workout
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
                        .foregroundStyle(theme.workout)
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

    /// Weekdays are stored the way `Calendar` numbers them — 1 = Sunday … 7 =
    /// Saturday — the same convention the schedule generator and
    /// `RecurrenceMatcher` use (CAL-1). Symbols are indexed 0-based.
    private var weekdayPicker: some View {
        var calendar = Calendar.wellnessGregorian
        calendar.locale = locale   // the app's language, not the region's
        let symbols = calendar.veryShortWeekdaySymbols
        let names = calendar.weekdaySymbols
        return HStack(spacing: 6) {
            ForEach(1...7, id: \.self) { weekday in
                let on = recurrenceDays.contains(weekday)
                Button {
                    if on { recurrenceDays.remove(weekday) } else { recurrenceDays.insert(weekday) }
                } label: {
                    Text(symbols[weekday - 1])
                        .font(.caption2)
                        .frame(width: 36, height: 36)
                        .background(on ? Color.accentColor : Color.secondary.opacity(0.2))
                        .foregroundStyle(on ? .white : .primary)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(names[weekday - 1]))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    @State private var focusedFoodId: String?

    // MARK: - Foods Section (tap to edit)

    @ViewBuilder
    private var foodsSection: some View {
        Section {
            // Sum of the rounded rows below (UI-9).
            NutritionSummaryRow(totals: displayedTotals())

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
                    Text("\(gramsValue(FoodNutritionMath.roundedInt(macros.protein))) \(String(localized: "macroP", bundle: .module))")
                    Text("\(gramsValue(FoodNutritionMath.roundedInt(macros.carbs))) \(String(localized: "macroC", bundle: .module))")
                    Text("\(gramsValue(FoodNutritionMath.roundedInt(macros.fat))) \(String(localized: "macroF", bundle: .module))")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(FoodNutritionMath.roundedInt(macros.kcal))")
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
                    macroColumn(label: "kcal", value: "\(FoodNutritionMath.roundedInt(macros.kcal))", color: theme.nutrition)
                    macroColumn(label: "macroP", value: gramsValue(FoodNutritionMath.roundedInt(macros.protein)), color: theme.protein)
                    macroColumn(label: "macroC", value: gramsValue(FoodNutritionMath.roundedInt(macros.carbs)), color: theme.carbs)
                    macroColumn(label: "macroF", value: gramsValue(FoodNutritionMath.roundedInt(macros.fat)), color: theme.fat)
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

    /// Sum of the rounded rows shown for each food (UI-9).
    private func displayedTotals() -> DisplayedMacros {
        DisplayedMacros.sum(templateItems.compactMap { item in
            mealStore.food(byId: item.foodId).map {
                DisplayedMacros(FoodNutritionMath.computeMacros($0, storedQuantity: item.amount))
            }
        })
    }

    // MARK: - Actions

    /// "Repeat until" starts a month after the first day.
    static func monthLater(_ date: Date) -> Date {
        Calendar.wellnessGregorian.date(byAdding: .month, value: 1, to: date) ?? date
    }

    private var problems: [EventDraftRules.Problem] {
        EventDraftRules.problems(title: title, start: scheduledAt,
                                 repeats: recurrenceType != .none, until: endsOn ? repeatUntil : nil)
    }

    private var recurrenceSentence: String {
        RecurrenceSentence(locale: locale).text(type: recurrenceType, days: recurrenceDays, interval: customInterval,
                                                start: scheduledAt,
                                                until: recurrenceType != .none && endsOn ? repeatUntil : nil)
    }

    /// The app's Gregorian calendar in the app's language: weeks start on Sunday and
    /// the pickers read right to left in Hebrew.
    private var pickerCalendar: Calendar {
        var cal = Calendar.wellnessGregorian
        cal.locale = locale
        return cal
    }

    /// Other plans within an hour of this one: said softly, never blocking.
    @ViewBuilder private var nearbyNote: some View {
        let nearby = calendarStore.nearbyEvents(at: scheduledAt, excluding: existingEvent?.id)
        if !nearby.isEmpty {
            let list = nearby.map { "\($0.title) \($0.scheduledAt.formatted(date: .omitted, time: .shortened))" }
                .formatted(.list(type: .and).locale(locale))
            Label {
                Text("eventNearby \(list)", bundle: .module)
            } icon: {
                Image(systemName: "info.circle")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("event.nearby")
        }
    }

    private func deleteEvent(_ event: ScheduledEvent, scope: EventDeleteScope) {
        Task {
            do {
                try await calendarStore.deleteEvent(id: event.id, scope: scope, on: occurrenceDate)
                dismiss()
            } catch {
                saveError = error.localizedDescription
            }
        }
    }

    /// A repeating event opened on a day after its first: the save asks whether the
    /// change is from that day on or for every day, past ones included (CAL-22).
    private var asksSaveScope: Bool {
        guard let e = existingEvent, e.recurrenceType != .none else { return false }
        let cal = Calendar.wellnessGregorian
        return LocalDate(occurrenceDate, calendar: cal) > LocalDate(e.scheduledAt, calendar: cal)
    }

    static func sameTime(as source: Date, on day: Date) -> Date {
        let cal = Calendar.wellnessGregorian
        let t = cal.dateComponents([.hour, .minute], from: source)
        return cal.date(bySettingHour: t.hour ?? 0, minute: t.minute ?? 0, second: 0, of: day) ?? day
    }

    /// `.occurrence` here means "from this day on"; `.series` edits every day.
    private func save(scope: EventDeleteScope) async {
        isSaving = true
        defer { isSaving = false }

        let templateId: String?
        switch type {
        case .meal:   templateId = selectedMealTemplateId
        case .workout: templateId = selectedWorkoutTemplateId
        default:      templateId = existingEvent?.templateId
        }

        do {
            // Patch the existing template rather than rebuilding it, so
            // favorites and the like survive; only write if something
            // changed, and mark it user-owned then so a later regeneration
            // doesn't delete the edit.
            if type == .workout, let tId = templateId, !workoutExercises.isEmpty,
               var template = workoutStore.templates.first(where: { $0.id == tId }) {
                let updated = workoutExercises.map { ex -> TemplateExercise in
                    var copy = ex
                    copy.templateId = tId
                    return copy
                }
                let current = template.exercises.sorted { $0.orderIndex < $1.orderIndex }
                if updated != current {
                    template.exercises = updated
                    template.origin = .user
                    try await workoutStore.updateTemplate(template)
                }
            }

            // DATA-2: the foods UI edited `templateItems`, but nothing ever
            // wrote them back. (Persisting item changes also needs
            // `updateMealTemplate` to diff items — DATA-1, in the meal store.)
            if type == .meal, let tId = templateId,
               var template = mealStore.mealTemplates.first(where: { $0.id == tId }) {
                let updated = templateItems.map { item -> MealTemplateItem in
                    var copy = item
                    copy.templateId = tId
                    return copy
                }
                if updated != template.items {
                    template.items = updated
                    template.origin = .user
                    try await mealStore.updateMealTemplate(template)
                }
            }

            // Start from the existing event so fields this form doesn't edit
            // (completedAt, recurrenceEndDate) aren't silently dropped (CAL-6).
            var event = existingEvent ?? ScheduledEvent(
                id: UUID().uuidString, title: title, type: type, scheduledAt: scheduledAt
            )
            event.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
            event.description = notes.isEmpty ? nil : notes
            event.type = type
            event.scheduledAt = scheduledAt
            if let e = existingEvent, asksSaveScope, scope == .series {
                // Every day: the series keeps its first day, at the new time.
                event.scheduledAt = Self.sameTime(as: scheduledAt, on: e.scheduledAt)
            }
            event.recurrenceType = recurrenceType
            event.recurrenceDays = recurrenceType == .weekly ? Array(recurrenceDays).sorted() : []
            event.customInterval = recurrenceType == .custom ? customInterval : nil
            event.recurrenceEndDate = recurrenceType != .none && endsOn ? repeatUntil : nil
            event.templateId = templateId
            if isNew {
                try await calendarStore.addEvent(event)
            } else if scope == .occurrence {
                try await calendarStore.updateEvent(event, fromDay: occurrenceDate)
            } else {
                try await calendarStore.updateEvent(event)
            }
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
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
                        Text(withUnit(restSeconds, key: "secondsAbbrev")).foregroundStyle(.secondary)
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
