import SwiftUI
import WellnessModels
import WellnessStores
import WellnessServices
import WellnessDomain

public struct MealsScreen: View {
    @Environment(\.wellnessTheme) private var theme
    @Environment(MealFeatureStore.self) private var mealStore
    @Environment(CalendarFeatureStore.self) private var calendarStore

    @AppStorage("global_timeframe_mode") private var timeframeRaw = "day"
    @AppStorage(Preferences.micronutrientsEnabledKey) private var micronutrientsEnabled = false
    @Environment(ProfileFeatureStore.self) private var profileStore
    @State private var selectedDate: Date = .now
    @State private var loggingEventIds: Set<String> = []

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
                    }
                }
            }

            Section {
                summaryBars
            }

            // Vitamins & minerals: only when switched on in Settings.
            if micronutrientsEnabled {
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

            Section {
                let favorites = mealStore.favoriteMealTemplates
                if favorites.isEmpty {
                    VStack(spacing: 6) {
                        Text("noFavoriteMeals", bundle: .module)
                            .foregroundStyle(.secondary)
                        Text("swipeToFavorite", bundle: .module)
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                } else {
                    ForEach(favorites) { template in
                        NavigationLink(value: AppRoute.mealTemplateEdit(id: template.id)) {
                            MealFavoriteRow(template: template)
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
                                Task {
                                    await mealStore.loadFoods()
                                    let meal = mealStore.mealFromTemplate(template)
                                    do { try await mealStore.addMeal(meal) } catch { mealStore.didFail = true }
                                }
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

            // MARK: - Daily menu
            // One list for the day: what was eaten, then what's still planned.
            // Tap the circle on a planned meal to log it.

            Section {
                let eatenEvents = completedMealEvents.filter { event in
                    !completedMeals.contains { $0.sourceEventId == event.id }
                }
                let planned = plannedMealEvents
                if completedMeals.isEmpty && eatenEvents.isEmpty && planned.isEmpty {
                    ContentUnavailableView(
                        String(localized: "noMealsLogged", bundle: .module),
                        systemImage: "fork.knife",
                        description: Text("tapToLogMeal", bundle: .module)
                    )
                } else {
                    ForEach(completedMeals) { meal in
                        NavigationLink(value: AppRoute.mealEdit(id: meal.id)) {
                            MealRow(meal: meal)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                Task { await mealStore.attempt { try await mealStore.deleteMeal(id: meal.id) } }
                            } label: {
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
                            Button { logAgain(meal) } label: {
                                Label(String(localized: "logAgain", bundle: .module), systemImage: "arrow.clockwise")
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
                                    Label(String(localized: "logMeal", bundle: .module), systemImage: "fork.knife")
                                }
                                .disabled(!canLog)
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
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Menu {
                    NavigationLink(value: AppRoute.mealEdit(id: nil)) {
                        Label(String(localized: "newMeal", bundle: .module), systemImage: "plus")
                    }
                    NavigationLink(value: AppRoute.mealTemplates) {
                        Label(String(localized: "fromTemplate", bundle: .module), systemImage: "doc.text")
                    }
                } label: {
                    Image(systemName: "plus")
                }
            }
            ToolbarItem(placement: .automatic) {
                NavigationLink(value: AppRoute.mealTemplates) {
                    Image(systemName: "doc.text")
                }
            }
            ToolbarItem(placement: .automatic) {
                NavigationLink(value: AppRoute.mealFoods) {
                    Image(systemName: "list.bullet")
                }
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

    /// The Dashboard's four bars, compact. Week mode shows the per-day average
    /// of the 7 days ending on the picked day against the daily targets.
    @ViewBuilder
    private var summaryBars: some View {
        let isWeek = timeframeRaw == "week"
        let shown = isWeek
            ? DisplayedMacros(NutritionMacros(
                kcal: mealStore.weekAverageKcal,
                protein: mealStore.weekTotalProtein / 7,
                carbs: mealStore.weekTotalCarbs / 7,
                fat: mealStore.weekTotalFat / 7))
            // The sum of the meal rows listed below (UI-9).
            : DisplayedMacros(meals: mealStore.todayMeals)
        VStack(alignment: .leading, spacing: 6) {
            if isWeek {
                Text(verbatim: "\(String(localized: "mealsWeekSummary", bundle: .module)) · \(String(localized: "perDayAverage", bundle: .module))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            if let profile = profileStore.profile {
                NutritionBars(shown: shown, targets: Preferences().effectiveTargets(for: profile), style: .compact)
            } else {
                NutritionSummaryRow(totals: shown)
            }
        }
        .padding(.vertical, 2)
    }

    private func reload() async {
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

    private func isLogged(_ event: ScheduledEvent) -> Bool {
        mealStore.todayMeals.contains { $0.sourceEventId == event.id }
    }

    /// Logs the planned meal, links it to its event (`sourceEventId`) and marks the
    /// event completed, so it can't be logged repeatedly (DATA-7).
    private func logPlanned(_ event: ScheduledEvent, template: MealTemplate) async {
        guard loggingEventIds.insert(event.id).inserted else { return }
        defer { loggingEventIds.remove(event.id) }
        await mealStore.loadFoods()
        let meal = mealStore.mealFromTemplate(template, sourceEventId: event.id)
        do {
            try await mealStore.addMeal(meal)
            // Done for the day being viewed, derived from the linked log (ARC-3).
            try await calendarStore.linkLog(eventId: event.id, on: selectedDate, logId: meal.id)
        } catch {
            mealStore.didFail = true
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
            HStack(spacing: 0) {
                Text("\(rounded)")
                Text(String(localized: "grams", bundle: .module))
            }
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
