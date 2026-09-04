import SwiftUI
import WellnessModels
import WellnessTrainer

/// A client's whole plan at a glance — what they're supposed to be doing, before
/// any question of whether they did it.
public struct ClientPlanScreen: View {
    let dataset: ClientDataset

    public init(dataset: ClientDataset) { self.dataset = dataset }

    private var weeklyWorkouts: [ScheduledEvent] {
        // One representative per weekday, since the plan repeats weekly.
        var seen = Set<Int>()
        return dataset.events
            .filter { $0.type == .workout }
            .sorted { $0.scheduledAt < $1.scheduledAt }
            .filter { event in
                guard let day = event.recurrenceDays.first else { return false }
                return seen.insert(day).inserted
            }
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
                ForEach(weeklyWorkouts, id: \.id) { event in
                    LabeledContent {
                        Text(event.scheduledAt, format: .dateTime.hour().minute())
                            .foregroundStyle(.secondary)
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(event.title)
                                Text(weekdayName(event.recurrenceDays.first))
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
        guard let day, day >= 0, day < 7 else { return "" }
        return Calendar.current.weekdaySymbols[day]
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
                                Text(String(format: "%.1f kg", w))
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
                if meal.note == "offPlan" {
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
                               value: String(format: "%.0f g", totals.protein))
                LabeledContent(String(localized: "carbs", bundle: .module),
                               value: String(format: "%.0f g", totals.carbs))
                LabeledContent(String(localized: "fat", bundle: .module),
                               value: String(format: "%.0f g", totals.fat))
            } header: {
                Text("mealTotals", bundle: .module)
            }
        }
        .accessibilityIdentifier("meal.detail")
        .navigationTitle(meal.name)
    }

    /// Renders the portion in the unit the food is actually priced in — a
    /// per-100g food shows grams, a per-piece food shows pieces.
    private func portionText(for item: MealItem) -> String {
        guard let food = dataset.foodMacros[item.foodId] else {
            return String(format: "%.1f", item.amount)
        }
        switch food.unit.lowercased() {
        case "100g": return String(format: "%.0f g", item.amount * 100)
        case "ml":   return String(format: "%.0f ml", item.amount)
        case "g":    return String(format: "%.0f g", item.amount)
        default:
            let n = item.amount
            return n == n.rounded()
                ? "\(Int(n)) × \(food.unit)"
                : String(format: "%.1f × %@", n, food.unit)
        }
    }
}
