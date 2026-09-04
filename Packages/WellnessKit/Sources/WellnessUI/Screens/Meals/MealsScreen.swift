import SwiftUI
import WellnessModels
import WellnessStores
import WellnessDomain

public struct MealsScreen: View {
    @Environment(MealFeatureStore.self) private var mealStore
    @Environment(CalendarFeatureStore.self) private var calendarStore

    @State private var selectedDate: Date = .now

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
                NutritionSummaryRow(
                    kcal: mealStore.totalKcal,
                    protein: mealStore.totalProtein,
                    carbs: mealStore.totalCarbs,
                    fat: mealStore.totalFat
                )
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
                                Task { try? await mealStore.toggleFavorite(id: template.id) }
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
                                    try? await mealStore.addMeal(meal)
                                }
                            } label: {
                                Label(String(localized: "logMeal", bundle: .module), systemImage: "fork.knife")
                            }
                            Button(role: .destructive) {
                                Task { try? await mealStore.toggleFavorite(id: template.id) }
                            } label: {
                                Label(String(localized: "removeFromFavorites", bundle: .module), systemImage: "star.slash")
                            }
                        }
                    }
                }
            } header: {
                Text("favorites", bundle: .module)
            }

            // MARK: - Planned Meals

            Section {
                let events = plannedMealEvents
                if events.isEmpty {
                    Text("noPlannedMeals", bundle: .module)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(events) { event in
                        PlannedMealRow(event: event)
                            .contextMenu {
                                if let tId = event.templateId,
                                   let template = mealStore.mealTemplates.first(where: { $0.id == tId }) {
                                    Button {
                                        Task {
                                            await mealStore.loadFoods()
                                            let meal = mealStore.mealFromTemplate(template)
                                            try? await mealStore.addMeal(meal)
                                        }
                                    } label: {
                                        Label(String(localized: "logMeal", bundle: .module), systemImage: "fork.knife")
                                    }
                                }
                            }
                    }
                }
            } header: {
                Text("plannedMeals", bundle: .module)
            }

            // MARK: - Completed Meals

            Section {
                let events = completedMealEvents
                if completedMeals.isEmpty && events.isEmpty {
                    ContentUnavailableView(
                        String(localized: "noMealsLogged", bundle: .module),
                        systemImage: "fork.knife",
                        description: Text("tapToLogMeal", bundle: .module)
                    )
                } else {
                    ForEach(events) { event in
                        CompletedEventRow(event: event)
                    }
                    ForEach(completedMeals) { meal in
                        NavigationLink(value: AppRoute.mealEdit(id: meal.id)) {
                            MealRow(meal: meal)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                Task { try? await mealStore.deleteMeal(id: meal.id) }
                            } label: {
                                Label(String(localized: "delete", bundle: .module), systemImage: "trash")
                            }
                        }
                    }
                }
            } header: {
                Text("completedMeals", bundle: .module)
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
            await mealStore.load()
            await mealStore.loadTemplates()
            await calendarStore.load()
        }
        .refreshable {
            await mealStore.load()
            await mealStore.loadTemplates()
            await calendarStore.load()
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
                Text("\(template.items.count) \(String(localized: "foods", bundle: .module))")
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

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(event.title)
                .font(.headline)
            Text(event.scheduledAt.formatted(date: .omitted, time: .shortened))
                .font(.caption)
                .foregroundStyle(.secondary)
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
    let meal: Meal

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(meal.name)
                    .font(.headline)
                Spacer()
                Text("\(Int(meal.totalKcal)) \(String(localized: "kcal", bundle: .module))")
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                MacroLabel(value: meal.totalProtein, label: "protein", color: .blue)
                MacroLabel(value: meal.totalCarbs, label: "carbs", color: .orange)
                MacroLabel(value: meal.totalFat, label: "fat", color: .yellow)
            }
            .font(.caption)
        }
        .padding(.vertical, 4)
    }
}

struct NutritionSummaryRow: View {
    let kcal: Double
    let protein: Double
    let carbs: Double
    let fat: Double

    var body: some View {
        VStack(spacing: 8) {
            Text("\(Int(kcal))")
                .font(.title.bold())
            Text("kcal", bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 20) {
                MacroLabel(value: protein, label: "protein", color: .blue)
                MacroLabel(value: carbs, label: "carbs", color: .orange)
                MacroLabel(value: fat, label: "fat", color: .yellow)
            }
            .font(.subheadline)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

struct MacroLabel: View {
    let value: Double
    let label: LocalizedStringKey
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            HStack(spacing: 0) {
                Text("\(Int(value))")
                Text(String(localized: "grams", bundle: .module))
            }
            Text(label, bundle: .module)
        }
        .foregroundStyle(.secondary)
    }
}
