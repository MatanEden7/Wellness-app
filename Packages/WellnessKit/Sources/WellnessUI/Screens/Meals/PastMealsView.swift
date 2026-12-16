import SwiftUI
import WellnessDomain
import WellnessModels
import WellnessStores

/// "Repeat a past meal": the last 7 days' meals by time of day (this meal's slot
/// first). One tap copies every item into the meal being filled, as one step with
/// one undo. Rows are list rows (leading — the right side in Hebrew).
struct PastMealsView: View {
    @Environment(MealFeatureStore.self) private var mealStore
    @Environment(\.locale) private var locale
    /// The meal being filled: left out of the list, its slot shown first.
    let targetMealId: String?
    let onBack: () -> Void
    let onRepeat: (Meal) -> Void

    @State private var groups: [PastMeals.Group]?

    /// Tests and the tour: show these groups instead of loading.
    init(targetMealId: String?, groups: [PastMeals.Group]? = nil,
         onBack: @escaping () -> Void, onRepeat: @escaping (Meal) -> Void) {
        self.targetMealId = targetMealId
        self.onBack = onBack
        self.onRepeat = onRepeat
        _groups = State(initialValue: groups)
    }

    var body: some View {
        List {
            if let groups {
                if groups.isEmpty {
                    Section {
                        Text("pastMealsEmpty", bundle: .module)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .multilineTextAlignment(.center)
                            .accessibilityIdentifier("pastMealsEmpty")
                    }
                }
                ForEach(groups, id: \.slot) { group in
                    Section {
                        ForEach(group.meals) { meal in
                            Button { onRepeat(meal) } label: { row(meal) }
                                .tint(.primary)
                                .accessibilityIdentifier("pastMeal-\(meal.id)")
                        }
                    } header: {
                        Text(slotLabel(group.slot))
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .navigationTitle(Text("pastMealsTitle", bundle: .module))
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button(action: onBack) {
                    Label(String(localized: "back", bundle: .module), systemImage: "chevron.backward")
                }
            }
        }
        .task {
            if groups == nil { groups = await mealStore.pastMeals(for: targetMealId) }
        }
    }

    private func row(_ meal: Meal) -> some View {
        let names = itemNames(meal)
        let day = dayLabel(meal)
        let kcal = "\(FoodNutritionMath.roundedInt(meal.totalKcal)) \(String(localized: "kcal", bundle: .module))"
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(meal.name).font(.body)
                Text(day).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text(kcal).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            Text(names.joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(meal.name), \(day)"))
        .accessibilityValue(Text(verbatim: [
            String(localized: "pastMealItemCount \(meal.items.count)", bundle: .module),
            String(localized: "a11yKcal \(FoodNutritionMath.roundedInt(meal.totalKcal))", bundle: .module),
            names.joined(separator: ", "),
        ].joined(separator: ", ")))
        .accessibilityHint(Text("pastMealRepeatHint", bundle: .module))
    }

    private func itemNames(_ meal: Meal) -> [String] {
        meal.items.map { item in
            if item.isQuickAdd { return item.quickName ?? String(localized: "quickAdd", bundle: .module) }
            return mealStore.food(byId: item.foodId)?.name ?? item.quickName
                ?? String(localized: "unknownFood", bundle: .module)
        }
    }

    /// "Today", "Yesterday", else the weekday (the list spans one week).
    private func dayLabel(_ meal: Meal) -> String {
        let today = mealStore.today
        if meal.date == today { return String(localized: "today", bundle: .module) }
        if meal.date == MealFeatureStore.dayBefore(today) { return String(localized: "yesterday", bundle: .module) }
        return MealFeatureStore.date(from: meal.date).formatted(Date.FormatStyle(locale: locale).weekday(.wide))
    }

    private func slotLabel(_ slot: MealTimeSlot) -> String {
        switch slot {
        case .breakfast: String(localized: "breakfast", bundle: .module)
        case .lunch: String(localized: "lunch", bundle: .module)
        case .snack: String(localized: "snack", bundle: .module)
        case .dinner: String(localized: "dinner", bundle: .module)
        case .late: String(localized: "lateSnack", bundle: .module)
        }
    }
}
