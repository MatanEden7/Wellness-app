import SwiftUI
import WellnessModels
import WellnessTrainer

/// A client's whole plan at a glance — what they're supposed to be doing, before
/// any question of whether they did it.
public struct ClientPlanScreen: View {
    let dataset: ClientDataset

    public init(dataset: ClientDataset) { self.dataset = dataset }

    /// One representative per weekday, since the plan repeats weekly. Every
    /// recurrence day counts (Mon/Wed/Fri is three, not one), and an event with
    /// no recurrence days counts on its own weekday instead of vanishing (TR-7).
    private var weeklyWorkouts: [(event: ScheduledEvent, weekday: Int)] {
        var seen = Set<Int>()
        var result: [(ScheduledEvent, Int)] = []
        let sorted = dataset.events
            .filter { $0.type == .workout }
            .sorted { $0.scheduledAt < $1.scheduledAt }
        for event in sorted {
            let days = event.recurrenceDays.isEmpty
                ? [dataset.tzCalendar.component(.weekday, from: event.scheduledAt)]
                : event.recurrenceDays
            for day in days where seen.insert(day).inserted {
                result.append((event, day))
            }
        }
        return result.sorted { $0.1 < $1.1 }.map { (event: $0.0, weekday: $0.1) }
    }

    private var dailyMeals: [ScheduledEvent] {
        var seen = Set<String>()
        return dataset.events
            .filter { $0.type == .meal }
            .sorted { $0.scheduledAt < $1.scheduledAt }
            .filter { seen.insert($0.title).inserted }
    }

    public var body: some View {
        List {
            Section {
                ForEach(weeklyWorkouts, id: \.weekday) { entry in
                    let event = entry.event
                    LabeledContent {
                        Text(event.scheduledAt, format: .dateTime.hour().minute())
                            .foregroundStyle(.secondary)
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(event.title)
                                Text(weekdayName(entry.weekday))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "dumbbell")
                        }
                    }
                }
            } header: {
                Text(String(format: String(localized: "planWorkoutsPerWeek", bundle: .module), weeklyWorkouts.count))
            }

            Section {
                ForEach(dailyMeals, id: \.id) { event in
                    LabeledContent {
                        Text(event.scheduledAt, format: .dateTime.hour().minute())
                            .foregroundStyle(.secondary)
                    } label: {
                        Label(event.title, systemImage: "fork.knife")
                    }
                }
            } header: {
                Text(String(format: String(localized: "planMealsPerDay", bundle: .module), dailyMeals.count))
            }

            Section {
                Label {
                    Text("planSleepNightly", bundle: .module)
                } icon: {
                    Image(systemName: "moon.zzz")
                }
            } header: {
                Text("planSleep", bundle: .module)
            }
        }
        .accessibilityIdentifier("plan.list")
        .navigationTitle(Text("planTitle", bundle: .module))
    }

    private func weekdayName(_ day: Int?) -> String {
        // Stored weekdays are Calendar-native: 1-7, 1 = Sunday (CAL-1).
        guard let day, (1...7).contains(day) else { return "" }
        return Calendar.current.weekdaySymbols[day - 1]
    }
}

/// One logged workout: every exercise, every set, the weight actually lifted.
public struct ClientWorkoutScreen: View {
    let session: WorkoutSession
    let exerciseNames: [String: String]

    public init(session: WorkoutSession, exerciseNames: [String: String]) {
        self.session = session
        self.exerciseNames = exerciseNames
    }

    private var grouped: [(exerciseId: String, sets: [SetEntry])] {
        let order = session.sets.sorted { $0.orderIndex < $1.orderIndex }
        var seen: [String] = []
        for s in order where !seen.contains(s.exerciseId) { seen.append(s.exerciseId) }
        return seen.map { id in (id, order.filter { $0.exerciseId == id }) }
    }

    private var totalVolume: Double {
        session.sets.reduce(0) { $0 + (($1.weight ?? 0) * Double($1.reps)) }
    }

    public var body: some View {
        List {
            Section {
                LabeledContent(String(localized: "workoutWhen", bundle: .module)) {
                    Text(session.startedAt, format: .dateTime.weekday(.wide).day().month().hour().minute())
                }
                if let ended = session.endedAt {
                    LabeledContent(
                        String(localized: "workoutDuration", bundle: .module),
                        value: String(format: String(localized: "durationMinutes", bundle: .module),
                                      Int(ended.timeIntervalSince(session.startedAt) / 60))
                    )
                }
                LabeledContent(
                    String(localized: "workoutTotalSets", bundle: .module),
                    value: "\(session.sets.count)"
                )
                LabeledContent(
                    String(localized: "workoutVolume", bundle: .module),
                    value: "\(Int(totalVolume)) \(String(localized: "kg", bundle: .module))"
                )
            }

            ForEach(grouped, id: \.exerciseId) { group in
                Section {
                    ForEach(Array(group.sets.enumerated()), id: \.element.id) { index, set in
                        HStack {
                            Text("\(index + 1)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 20, alignment: .leading)
                            Text("\(set.reps) \(String(localized: "reps", bundle: .module))")
                            Spacer()
                            if let w = set.weight {
                                Text(String(format: "%.1f", w) + " "
                                     + String(localized: "kg", bundle: .module))
                                    .font(.body.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text(exerciseNames[group.exerciseId] ?? group.exerciseId)
                }
            }
        }
        .accessibilityIdentifier("workout.detail")
        .navigationTitle(session.note ?? String(localized: "workoutTitle", bundle: .module))
    }
}

/// One logged meal: every food, the portion, and what it added up to.
public struct ClientMealScreen: View {
    let meal: Meal
    let dataset: ClientDataset

    public init(meal: Meal, dataset: ClientDataset) {
        self.meal = meal
        self.dataset = dataset
    }

    public var body: some View {
        let totals = dataset.totals(for: meal)
        return List {
            Section {
                LabeledContent(String(localized: "mealWhen", bundle: .module)) {
                    Text(meal.loggedAt ?? meal.createdAt,
                         format: .dateTime.weekday(.wide).day().month().hour().minute())
                }
                if meal.isOffPlanSample {
                    Label {
                        Text("mealOffPlanBadge", bundle: .module)
                            .font(.subheadline)
                    } icon: {
                        Image(systemName: "exclamationmark.circle")
                    }
                    .foregroundStyle(.blue)
                }
            }

            Section {
                ForEach(meal.items, id: \.id) { item in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(dataset.foodNames[item.foodId] ?? item.foodId)
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            Text("\(Int(item.kcal)) \(String(localized: "kcal", bundle: .module))")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Text(portionText(for: item))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 1)
                }
            } header: {
                Text("mealFoods", bundle: .module)
            }

            Section {
                LabeledContent(String(localized: "calories", bundle: .module),
                               value: "\(Int(totals.kcal)) \(String(localized: "kcal", bundle: .module))")
                LabeledContent(String(localized: "protein", bundle: .module),
                               value: gramsText(totals.protein))
                LabeledContent(String(localized: "carbs", bundle: .module),
                               value: gramsText(totals.carbs))
                LabeledContent(String(localized: "fat", bundle: .module),
                               value: gramsText(totals.fat))
            } header: {
                Text("mealTotals", bundle: .module)
            }
        }
        .accessibilityIdentifier("meal.detail")
        .navigationTitle(meal.name)
    }

    private func gramsText(_ value: Double) -> String {
        String(format: "%.0f", value) + " " + String(localized: "grams", bundle: .module)
    }

    /// Renders the portion in the unit the food is actually priced in — a
    /// per-100g food shows grams, a per-piece food shows pieces.
    private func portionText(for item: MealItem) -> String {
        guard let food = dataset.foodMacros[item.foodId] else {
            return String(format: "%.1f", item.amount)
        }
        switch food.unit.lowercased() {
        case "100g": return gramsText(item.amount * 100)
        case "ml":
            return String(format: "%.0f", item.amount) + " "
                + String(localized: "servingUnitMl", bundle: .module)
        case "g":    return gramsText(item.amount)
        default:
            let n = item.amount
            // Count-style units ("piece", "slice", …) go through the catalog rather
            // than showing the stored English token (L10N-1).
            let unit = FoodServingUnit(rawValue: food.unit.lowercased()).map(servingUnitLabel) ?? food.unit
            return n == n.rounded()
                ? "\(Int(n)) × \(unit)"
                : String(format: "%.1f × %@", n, unit)
        }
    }
}
