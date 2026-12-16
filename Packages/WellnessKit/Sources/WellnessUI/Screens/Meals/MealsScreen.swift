import SwiftUI
import WellnessModels
import WellnessStores
import WellnessServices
import WellnessDomain

public struct MealsScreen: View {
    @Environment(\.wellnessTheme) private var theme
    @Environment(MealFeatureStore.self) private var mealStore
    @Environment(CalendarFeatureStore.self) private var calendarStore
    @Environment(AppRouter.self) private var router

    @AppStorage("global_timeframe_mode") private var timeframeRaw = "day"
    @AppStorage(Preferences.micronutrientsEnabledKey) private var micronutrientsEnabled = false
    @Environment(\.proFeatures) private var proFeatures
    @Environment(ProfileFeatureStore.self) private var profileStore
    @State private var selectedDate: Date = .now
    @State private var loggingEventIds: Set<String> = []
    @State private var showNewFood = false
    /// The meal the food picker adds to (long-press → Add food).
    @State private var addingFoodTo: Meal?
    /// The last quick multi-add, while its Undo is on screen.
    @State private var lastMultiAdd: MealItemsAdded?
    /// A favourite logged with one tap, for its Undo.
    @State private var lastFavoriteLog: Meal?
    /// A recurring planned meal waiting for "this day / every day".
    @State private var pendingPlanDelete: ScheduledEvent?
    /// A day or a meal waiting for its target date (F2).
    @State private var copying: MealCopySubject?
    /// Logged meals on the day before the one shown: offered as a one-tap copy
    /// while the shown day is still empty.
    @State private var previousDayCount = 0

    public init() {}

    private var plannedMealEvents: [ScheduledEvent] {
        calendarStore.eventsForDate(selectedDate)
            .filter { $0.type == .meal && $0.status == .planned }
    }

    private var completedMeals: [Meal] {
        mealStore.todayMeals
    }

    private var completedMealEvents: [ScheduledEvent] {
        calendarStore.eventsForDate(selectedDate)
            .filter { $0.type == .meal && $0.status == .completed }
    }

    public var body: some View {
        List {
            Section {
                DatePicker(
                    String(localized: "date", bundle: .module),
                    selection: $selectedDate,
                    displayedComponents: .date
                )
                .datePickerStyle(.compact)
                .onChange(of: selectedDate) { _, newDate in
                    Task {
                        await mealStore.selectDate(MealFeatureStore.dateInt(from: newDate))
                        await refreshPreviousDay()
                    }
                }
                // Copy the whole day's logged meals to another date (F2).
                let copyable = completedMeals.filter { !$0.items.isEmpty }
                if !copyable.isEmpty {
                    Button {
                        copying = .day(mealStore.selectedDate, mealCount: copyable.count)
                    } label: {
                        Label(String(localized: "copyDayTo", bundle: .module), systemImage: "doc.on.doc")
                    }
                }
            }

            Section {
                summaryBars
            }

            // Vitamins & minerals: a Pro feature (ReleaseScope.proMicronutrients),
            // shown only when switched on in Settings.
            if proFeatures.showsMicronutrients(enabledByUser: micronutrientsEnabled) {
                let isWeek = timeframeRaw == "week"
                let periodMeals = isWeek ? mealStore.weekMeals : mealStore.todayMeals
                Section {
                    NavigationLink {
                        MicronutrientsScreen(meals: periodMeals, isWeek: isWeek)
                    } label: {
                        MicronutrientSummaryCard(
                            report: MicronutrientReporting.report(meals: periodMeals, profile: profileStore.profile)
                        )
                    }
                }
            }

            // MARK: - Favorites

            // Hidden while empty; the "no favourites yet" hint is parked (ReleaseScope).
            let favorites = mealStore.favoriteMealTemplates
            if !favorites.isEmpty || ReleaseScope.showsEmptyFavorites {
                Section {
                    if favorites.isEmpty {
                        VStack(spacing: 6) {
                            Text("noFavoriteMeals", bundle: .module)
                                .foregroundStyle(.secondary)
                            Text("swipeToFavorite", bundle: .module)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                    } else {
                        ForEach(favorites) { template in
                            NavigationLink(value: AppRoute.mealTemplateEdit(id: template.id)) {
                                HStack {
                                    MealFavoriteRow(template: template)
                                    Spacer()
                                    // One tap logs it now (was: long press, then "Log meal").
                                    Button { logFavorite(template) } label: {
                                        Image(systemName: "plus.circle.fill")
                                            .font(.title2)
                                            .foregroundStyle(theme.nutrition)
                                    }
                                    .buttonStyle(.borderless)
                                    .accessibilityLabel(Text("logMeal", bundle: .module))
                                    .accessibilityIdentifier("favorite.log.\(template.id)")
                                }
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    Task { await mealStore.attempt { try await mealStore.toggleFavorite(id: template.id) } }
                                } label: {
                                    Label(String(localized: "removeFromFavorites", bundle: .module), systemImage: "star.slash")
                                }
                                .tint(.yellow)
                            }
                            .contextMenu {
                                Button {
                                    logFavorite(template)
                                } label: {
                                    Label(String(localized: "logMeal", bundle: .module), systemImage: "fork.knife")
                                }
                                Button(role: .destructive) {
                                    Task { await mealStore.attempt { try await mealStore.toggleFavorite(id: template.id) } }
                                } label: {
                                    Label(String(localized: "removeFromFavorites", bundle: .module), systemImage: "star.slash")
                                }
                            }
                        }
                    }
                } header: {
                    Text("favorites", bundle: .module)
                }
            }

            // MARK: - Daily menu
            // One list for the day: what was eaten, then what's still planned.
            // Tap the circle on a planned meal to log it.

            Section {
                let eatenEvents = completedMealEvents.filter { event in
                    !completedMeals.contains { $0.sourceEventId == event.id }
                }
                let planned = plannedMealEvents
                if completedMeals.isEmpty && eatenEvents.isEmpty && planned.isEmpty {
                    ContentUnavailableView {
                        Label(String(localized: "noMealsLogged", bundle: .module), systemImage: "fork.knife")
                    } description: {
                        Text("tapToLogMeal", bundle: .module)
                    } actions: {
                        if previousDayCount > 0 {
                            copyPreviousDayButton
                        }
                    }
                } else {
                    ForEach(completedMeals) { meal in
                        NavigationLink(value: AppRoute.mealEdit(id: meal.id)) {
                            MealRow(meal: meal)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) { deleteMeal(meal) } label: {
                                Label(String(localized: "delete", bundle: .module), systemImage: "trash")
                            }
                        }
                        .swipeActions(edge: .leading) {
                            Button { logAgain(meal) } label: {
                                Label(String(localized: "logAgain", bundle: .module), systemImage: "arrow.clockwise")
                            }
                            .tint(theme.nutrition)
                        }
                        .contextMenu {
                            Button { addingFoodTo = meal } label: {
                                Label(String(localized: "addFood", bundle: .module), systemImage: "plus.circle")
                            }
                            Button { logAgain(meal) } label: {
                                Label(String(localized: "logAgain", bundle: .module), systemImage: "arrow.clockwise")
                            }
                            Button { copying = .meal(meal) } label: {
                                Label(String(localized: "copyMealTo", bundle: .module), systemImage: "doc.on.doc")
                            }
                            Divider()
                            Button(role: .destructive) { deleteMeal(meal) } label: {
                                Label(String(localized: "delete", bundle: .module), systemImage: "trash")
                            }
                        }
                    }
                    ForEach(eatenEvents) { event in
                        CompletedEventRow(event: event)
                    }
                    ForEach(planned) { event in
                        let template = event.templateId.flatMap { tId in
                            mealStore.mealTemplates.first { $0.id == tId }
                        }
                        // Already logged (a meal links to this event) or a tap is
                        // in flight: don't allow a second log (DATA-7).
                        let canLog = template != nil && !isLogged(event) && !loggingEventIds.contains(event.id)
                        PlannedMealRow(event: event, canLog: canLog) {
                            if let template { Task { await logPlanned(event, template: template) } }
                        }
                        .contextMenu {
                            if let template {
                                Button {
                                    Task { await logPlanned(event, template: template) }
                                } label: {
                                    Label(String(localized: "logMeal", bundle: .module), systemImage: "checkmark.circle")
                                }
                                .disabled(!canLog)
                                // Logs the planned meal, then opens the food picker on it.
                                Button {
                                    Task {
                                        if let meal = await logPlanned(event, template: template) { addingFoodTo = meal }
                                    }
                                } label: {
                                    Label(String(localized: "addFood", bundle: .module), systemImage: "plus.circle")
                                }
                                .disabled(!canLog)
                            }
                            Divider()
                            Button(role: .destructive) { deletePlanned(event) } label: {
                                Label(String(localized: "delete", bundle: .module), systemImage: "trash")
                            }
                        }
                    }
                }
            } header: {
                Text("mealsDailyMenu", bundle: .module)
            }
        }
        #if os(iOS)
        .listRowSpacing(2)
        #endif
        .navigationTitle(Text("meals", bundle: .module))
        .overlay(alignment: .bottom) {
            if let logged = lastFavoriteLog {
                MealsUndoToast(count: logged.items.count) { undoFavorite(logged) }
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: logged.id) {
                        try? await Task.sleep(for: .seconds(6))
                        if lastFavoriteLog?.id == logged.id { withAnimation { lastFavoriteLog = nil } }
                    }
            } else if let added = lastMultiAdd {
                MealsUndoToast(count: added.count) { undo(added) }
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: added.id) {
                        // Goes by itself after a few seconds (a new add restarts it).
                        try? await Task.sleep(for: .seconds(6))
                        if lastMultiAdd?.id == added.id { withAnimation { lastMultiAdd = nil } }
                    }
            }
        }
        .sheet(item: $addingFoodTo) { meal in
            NavigationStack {
                FoodSelectorSheet(onSelect: { item in addFood(item, to: meal) }, allowsQuickAdd: true,
                                  onSelectMany: { items in addFoods(items, to: meal) },
                                  onRepeatMeal: { source in repeatMeal(source, into: meal) },
                                  targetMealId: meal.id)
            }
        }
        .sheet(item: $copying) { subject in
            NavigationStack {
                CopyToDateSheet(subject: subject) { target in copy(subject, to: target) }
            }
        }
        .confirmationDialog(
            Text("deleteRecurringEventTitle", bundle: .module),
            isPresented: Binding(get: { pendingPlanDelete != nil }, set: { if !$0 { pendingPlanDelete = nil } }),
            titleVisibility: .visible,
            presenting: pendingPlanDelete
        ) { event in
            Button(role: .destructive) {
                removePlanned(event, scope: .occurrence)
            } label: { Text("deleteThisOccurrence", bundle: .module) }
            Button(role: .destructive) {
                removePlanned(event, scope: .series)
            } label: { Text("deleteWholeSeries", bundle: .module) }
            Button(role: .cancel) {} label: { Text("cancel", bundle: .module) }
        }
        // Every add action and the template / food lists live in one floating
        // button over the Home tab, instead of three toolbar icons.
        .safeAreaInset(edge: .bottom) {
            FloatingAddMenu {
                Section {
                    Button { router.mealsPath.append(.mealEdit(id: nil)) } label: {
                        Label(String(localized: "quickMeal", bundle: .module), systemImage: "bolt")
                    }
                    Button { router.mealsPath.append(.mealTemplates) } label: {
                        Label(String(localized: "fromTemplate", bundle: .module), systemImage: "doc.text")
                    }
                }
                Section {
                    Button { router.mealsPath.append(.mealTemplateEdit(id: nil)) } label: {
                        Label(String(localized: "newMealTemplate", bundle: .module), systemImage: "doc.badge.plus")
                    }
                    Button { showNewFood = true } label: {
                        Label(String(localized: "newFood", bundle: .module), systemImage: "carrot")
                    }
                    Button { router.mealsPath.append(.recipeEdit(id: nil)) } label: {
                        Label(String(localized: "newRecipe", bundle: .module), systemImage: "frying.pan")
                    }
                }
                Section {
                    Button { router.mealsPath.append(.mealTemplates) } label: {
                        Label(String(localized: "mealTemplates", bundle: .module), systemImage: "list.bullet.rectangle")
                    }
                    Button { router.mealsPath.append(.recipes) } label: {
                        Label(String(localized: "recipes", bundle: .module), systemImage: "book")
                    }
                    Button { router.mealsPath.append(.mealFoods) } label: {
                        Label(String(localized: "foodCatalog", bundle: .module), systemImage: "list.bullet")
                    }
                }
            }
        }
        .sheet(isPresented: $showNewFood) {
            NavigationStack {
                FoodEditorSheet(food: nil)
            }
        }
        .task {
            await reload()
        }
        .refreshable {
            await reload()
        }
        .onChange(of: timeframeRaw) { _, _ in Task { await mealStore.loadWeek() } }
        .alert(Text("somethingWentWrong", bundle: .module),
               isPresented: Binding(get: { mealStore.didFail },
                                    set: { if !$0 { mealStore.didFail = false } })) {
            Button { } label: { Text("ok", bundle: .module) }
        } message: {
            Text("saveFailed", bundle: .module)
        }
    }

    /// Same meals as the day before, in one tap (most days look alike).
    private var copyPreviousDayButton: some View {
        Button {
            let target = mealStore.selectedDate
            copy(.day(MealFeatureStore.dayBefore(target), mealCount: previousDayCount), to: target)
        } label: {
            Label {
                Text("copyPreviousDay \(previousDayCount)", bundle: .module)
            } icon: {
                Image(systemName: "doc.on.doc")
            }
        }
        .buttonStyle(.borderedProminent)
        .accessibilityIdentifier("copyPreviousDayButton")
    }

    /// The Dashboard's four bars, for the day picked above — always one day,
    /// whatever the Day/Week mode. The sum of the meal rows listed below (UI-9).
    @ViewBuilder
    private var summaryBars: some View {
        let shown = DisplayedMacros(meals: mealStore.todayMeals)
        if let profile = profileStore.profile {
            NutritionBars(shown: shown, targets: Preferences().effectiveTargets(for: profile))
                .padding(.vertical, 4)
        } else {
            NutritionSummaryRow(totals: shown)
        }
    }

    private func refreshPreviousDay() async {
        previousDayCount = await mealStore.previousDayCopyableCount()
    }

    private func reload() async {
        await refreshPreviousDay()
        await mealStore.load()
        await mealStore.loadWeek()
        await mealStore.loadTemplates()
        await calendarStore.load()
    }

    /// Copies a logged meal to today, then shows today so the copy is visible.
    private func logAgain(_ meal: Meal) {
        Task {
            await mealStore.attempt {
                try await mealStore.addMeal(mealStore.copyForToday(meal))
            }
            selectedDate = .now
        }
    }

    /// Copies a day or a meal (F2), then shows the target day so the copy is visible.
    private func copy(_ subject: MealCopySubject, to target: Int) {
        Task {
            await mealStore.attempt("copy meals") {
                switch subject {
                case .day(let source, _): try await mealStore.copyDay(from: source, to: target)
                case .meal(let meal): try await mealStore.copyMeal(meal, to: target)
                }
            }
            selectedDate = MealFeatureStore.date(from: target)
        }
    }

    private func isLogged(_ event: ScheduledEvent) -> Bool {
        mealStore.todayMeals.contains { $0.sourceEventId == event.id }
    }

    /// Logs the planned meal, links it to its event (`sourceEventId`) and marks the
    /// event completed, so it can't be logged repeatedly (DATA-7).
    @discardableResult
    private func logPlanned(_ event: ScheduledEvent, template: MealTemplate) async -> Meal? {
        guard loggingEventIds.insert(event.id).inserted else { return nil }
        defer { loggingEventIds.remove(event.id) }
        await mealStore.loadFoods()
        let meal = mealStore.mealFromTemplate(template, sourceEventId: event.id)
        do {
            try await mealStore.addMeal(meal)
            // Done for the day being viewed, derived from the linked log (ARC-3).
            try await calendarStore.linkLog(eventId: event.id, on: selectedDate, logId: meal.id)
            return meal
        } catch {
            mealStore.didFail = true
            return nil
        }
    }

    /// Deletes a logged meal. If it fulfilled a planned meal, that plan goes back
    /// to "planned" for the day instead of staying done with no log behind it.
    private func deleteMeal(_ meal: Meal) {
        Task {
            await mealStore.attempt {
                try await mealStore.deleteMeal(id: meal.id)
                if let eventId = meal.sourceEventId {
                    try await calendarStore.unlinkLog(eventId: eventId, on: selectedDate)
                }
            }
        }
    }

    /// Quick multi-add: every picked food into the meal in one step, with one Undo.
    private func addFoods(_ items: [MealItem], to meal: Meal) {
        Task {
            await mealStore.attempt("multi-add") {
                let added = try await mealStore.addItems(items, toMealId: meal.id)
                withAnimation { lastFavoriteLog = nil; lastMultiAdd = added }
                AccessibilityNotification.Announcement(
                    String(localized: "multiAddedToast \(added.count)", bundle: .module)).post()
            }
        }
    }

    /// "Repeat a past meal": its items into this meal in one step, with the same Undo.
    private func repeatMeal(_ source: Meal, into meal: Meal) {
        Task {
            await mealStore.attempt("repeat meal") {
                let added = try await mealStore.repeatMeal(source, into: meal.id)
                withAnimation { lastMultiAdd = added }
                AccessibilityNotification.Announcement(
                    String(localized: "multiAddedToast \(added.count)", bundle: .module)).post()
            }
        }
    }

    /// A favourite logged now, in one tap, with Undo.
    private func logFavorite(_ template: MealTemplate) {
        Task {
            await mealStore.attempt("log favourite") {
                let meal = try await mealStore.logTemplate(template)
                withAnimation { lastMultiAdd = nil; lastFavoriteLog = meal }
                AccessibilityNotification.Announcement(
                    String(localized: "multiAddedToast \(meal.items.count)", bundle: .module)).post()
            }
        }
    }

    private func undoFavorite(_ meal: Meal) {
        withAnimation { lastFavoriteLog = nil }
        deleteMeal(meal)
    }

    private func undo(_ added: MealItemsAdded) {
        withAnimation { lastMultiAdd = nil }
        Task { await mealStore.attempt("undo multi-add") { try await mealStore.undoAdd(added) } }
    }

    /// Appends a picked food to a logged meal and saves it.
    private func addFood(_ item: MealItem, to meal: Meal) {
        Task {
            await mealStore.attempt {
                guard var current = await mealStore.meal(byId: meal.id) else { return }
                var added = item
                added.mealId = current.id
                current.items.append(added)
                current.updatedAt = .now
                try await mealStore.updateMeal(current)
            }
        }
    }

    /// A one-off plan is deleted outright; a repeating one asks: this day or every day.
    private func deletePlanned(_ event: ScheduledEvent) {
        if event.recurrenceType == .none {
            removePlanned(event, scope: .series)
        } else {
            pendingPlanDelete = event
        }
    }

    private func removePlanned(_ event: ScheduledEvent, scope: EventDeleteScope) {
        Task {
            do {
                try await calendarStore.deleteEvent(id: event.id, scope: scope, on: selectedDate)
            } catch {
                mealStore.didFail = true
            }
        }
    }
}

// MARK: - Row Views

struct MealFavoriteRow: View {
    let template: MealTemplate

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "star.fill")
                    .font(.caption)
                    .foregroundStyle(.yellow)
                Text(template.name)
                    .font(.headline)
            }
            HStack {
                Text("\(template.items.count) foods", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if template.origin == .generated {
                    Text("generated", bundle: .module)
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.fill.tertiary)
                        .clipShape(Capsule())
                }
            }
        }
        .padding(.vertical, 2)
    }
}

struct PlannedMealRow: View {
    let event: ScheduledEvent
    var canLog = false
    var log: () -> Void = {}

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(event.title)
                    .font(.headline)
                Text(event.scheduledAt.formatted(date: .omitted, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(action: log) {
                Image(systemName: "circle")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .disabled(!canLog)
            .accessibilityLabel(Text("logMeal", bundle: .module))
        }
        .padding(.vertical, 2)
    }
}

struct CompletedEventRow: View {
    let event: ScheduledEvent

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(event.title)
                    .font(.headline)
                Text(event.completedAt?.formatted(date: .omitted, time: .shortened)
                     ?? event.scheduledAt.formatted(date: .omitted, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
        }
        .padding(.vertical, 2)
    }
}

struct MealRow: View {
    @Environment(\.wellnessTheme) private var theme
    let meal: Meal

    /// Sum of the item rows as displayed (UI-9).
    private var shown: DisplayedMacros { DisplayedMacros(meal) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(meal.name)
                    .font(.headline)
                Spacer()
                Text("\(shown.kcal) \(String(localized: "kcal", bundle: .module))")
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                MacroLabel(rounded: shown.protein, label: "protein", color: theme.protein)
                MacroLabel(rounded: shown.carbs, label: "carbs", color: theme.carbs)
                MacroLabel(rounded: shown.fat, label: "fat", color: theme.fat)
            }
            .font(.caption)
        }
        .padding(.vertical, 4)
    }
}

struct NutritionSummaryRow: View {
    @Environment(\.wellnessTheme) private var theme
    let totals: DisplayedMacros

    /// A total already built from displayed rows (see `DisplayedMacros`).
    init(totals: DisplayedMacros) { self.totals = totals }

    /// A single figure (e.g. a per-day average): each value is rounded once.
    init(kcal: Double, protein: Double, carbs: Double, fat: Double) {
        totals = DisplayedMacros(NutritionMacros(kcal: kcal, protein: protein, carbs: carbs, fat: fat))
    }

    var body: some View {
        VStack(spacing: 8) {
            Text("\(totals.kcal)")
                .font(.title.bold())
            Text("kcal", bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 20) {
                MacroLabel(rounded: totals.protein, label: "protein", color: theme.protein)
                MacroLabel(rounded: totals.carbs, label: "carbs", color: theme.carbs)
                MacroLabel(rounded: totals.fat, label: "fat", color: theme.fat)
            }
            .font(.subheadline)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

struct MacroLabel: View {
    let rounded: Int
    let label: LocalizedStringKey
    let color: Color

    init(rounded: Int, label: LocalizedStringKey, color: Color) {
        self.rounded = rounded; self.label = label; self.color = color
    }

    init(value: Double, label: LocalizedStringKey, color: Color) {
        self.init(rounded: FoodNutritionMath.roundedInt(value), label: label, color: color)
    }

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(verbatim: gramsValue(rounded))
            Text(label, bundle: .module)
        }
        .foregroundStyle(.secondary)
    }
}

// MARK: - Shared helpers

/// Language used for unit tokens ("g", "slice") — follows the UI language (UI-4).
func currentUnitLanguage() -> AppLanguage {
    Bundle.main.preferredLocalizations.first?.hasPrefix("he") == true ? .hebrew : .english
}
