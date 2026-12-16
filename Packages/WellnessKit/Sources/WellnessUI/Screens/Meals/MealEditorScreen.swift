import SwiftUI
import WellnessModels
import WellnessStores
import WellnessDomain

public struct MealEditorScreen: View {
    @Environment(MealFeatureStore.self) private var mealStore
    @Environment(\.dismiss) private var dismiss

    let editingMealId: String?

    @State private var name = ""
    @State private var note = ""
    @State private var date: Date = .now
    @State private var items: [MealItem] = []
    @State private var showFoodSelector = false
    @State private var showQuickAdd = false
    @State private var isSaving = false
    @State private var saveFailed = false
    /// The stored meal when editing: the edit starts from this, so `createdAt`,
    /// `sourceEventId` and friends survive (DATA-3).
    @State private var loadedMeal: Meal?
    @State private var didLoad = false
    /// The picker opened by itself once on a new empty meal (logging speed).
    @State private var didAutoOpenPicker = false

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var isNew: Bool { editingMealId == nil }

    public init(mealId: String? = nil) {
        self.editingMealId = mealId
    }

    public var body: some View {
        Form {
            Section {
                TextField(String(localized: "mealName", bundle: .module), text: $name)
                DatePicker(String(localized: "date", bundle: .module), selection: $date, displayedComponents: [.date, .hourAndMinute])
                TextField(String(localized: "noteLabel", bundle: .module), text: $note, axis: .vertical)
                    .lineLimit(2...4)
            }

            Section {
                // Sum of the rounded item rows below (UI-9).
                NutritionSummaryRow(totals: DisplayedMacros.sum(items.map(DisplayedMacros.init(_:))))
            }

            Section {
                if items.isEmpty {
                    Text("noFoodsAdded", bundle: .module)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(items) { item in
                        MealItemRow(item: item, food: item.isQuickAdd ? nil : mealStore.food(byId: item.foodId))
                    }
                    .onDelete { indices in
                        items.remove(atOffsets: indices)
                    }
                }
                Button {
                    showFoodSelector = true
                } label: {
                    Label(String(localized: "addFood", bundle: .module), systemImage: "plus.circle")
                }
                Button {
                    showQuickAdd = true
                } label: {
                    Label(String(localized: "quickAdd", bundle: .module), systemImage: "bolt.fill")
                }
                .accessibilityIdentifier("mealEditorQuickAdd")
            } header: {
                Text("foods", bundle: .module)
            }
        }
        .navigationTitle(Text(isNew
            ? String(localized: "newMeal", bundle: .module)
            : String(localized: "editMeal", bundle: .module)))
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button { Task { await save() } } label: { Text("save", bundle: .module) }
                    .disabled(trimmedName.isEmpty || isSaving)
            }
        }
        .sheet(isPresented: $showFoodSelector) {
            NavigationStack {
                FoodSelectorSheet(onSelect: { item in
                    items.append(item)
                }, allowsQuickAdd: true,
                // The meal isn't saved yet: picked foods join the list (removable there).
                onSelectMany: { items.append(contentsOf: $0) },
                onRepeatMeal: { source in
                    items.append(contentsOf: source.items.map { MealFeatureStore.copiedItem($0, into: editingMealId ?? "") })
                },
                targetMealId: editingMealId)
            }
        }
        .sheet(isPresented: $showQuickAdd) {
            NavigationStack {
                QuickAddForm { item in items.append(item) }
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button { showQuickAdd = false } label: { Text("cancel", bundle: .module) }
                        }
                    }
            }
        }
        .alert(Text("somethingWentWrong", bundle: .module), isPresented: $saveFailed) {
            Button { } label: { Text("ok", bundle: .module) }
        } message: {
            Text("saveFailed", bundle: .module)
        }
        .task {
            await mealStore.loadFoods()
            // Only once: re-running on every appear would wipe unsaved edits.
            guard !didLoad else { return }
            didLoad = true
            if let id = editingMealId, let meal = await mealStore.meal(byId: id) {
                loadedMeal = meal
                name = meal.name
                note = meal.note ?? ""
                // `meal.date` is day-only (midnight); `loggedAt` carries the time
                // of day the picker must show and keep.
                date = meal.loggedAt ?? MealFeatureStore.date(from: meal.date)
                items = meal.items
            } else if name.isEmpty {
                name = defaultMealName()
                date = newMealDate()
            }
            // A new empty meal goes straight to the food picker: one tap less on
            // every way of logging a food (docs/LOGGING_SPEED.md).
            if MealLoggingDefaults.opensFoodPicker(isNew: isNew, itemCount: items.count,
                                                   alreadyOpened: didAutoOpenPicker) {
                didAutoOpenPicker = true
                showFoodSelector = true
            }
        }
    }

    /// A new meal is filed under the day selected on the Meals screen (not always
    /// today), at the current time of day (DATA-6).
    private func newMealDate() -> Date {
        let cal = Calendar.current
        let day = MealFeatureStore.date(from: mealStore.selectedDate)
        if cal.isDateInToday(day) { return .now }
        let time = cal.dateComponents([.hour, .minute], from: .now)
        return cal.date(bySettingHour: time.hour ?? 12, minute: time.minute ?? 0, second: 0, of: day) ?? day
    }

    private func save() async {
        guard !isSaving else { return }        // double-tap guard (DATA-12)
        isSaving = true
        defer { isSaving = false }
        let dateInt = MealFeatureStore.dateInt(from: date)
        let mealId = editingMealId ?? UUID().uuidString
        let updatedItems = items.map { item in
            var copy = item
            copy.mealId = mealId
            return copy
        }
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        var meal = loadedMeal ?? Meal(id: mealId, date: dateInt, name: trimmedName)
        meal.date = dateInt
        meal.name = trimmedName
        meal.note = trimmedNote.isEmpty ? nil : trimmedNote
        meal.loggedAt = date
        meal.updatedAt = .now
        meal.items = updatedItems
        do {
            if isNew {
                try await mealStore.addMeal(meal)
            } else {
                try await mealStore.updateMeal(meal)
            }
            dismiss()
        } catch {
            saveFailed = true          // stay open; nothing was silently dropped (DATA-11)
        }
    }

    /// The slot of the time of day (by the store's clock) as the meal's name.
    private func defaultMealName() -> String {
        switch mealStore.newMealSlot {
        case .breakfast: String(localized: "breakfast", bundle: .module)
        case .lunch:     String(localized: "lunch", bundle: .module)
        case .snack:     String(localized: "snack", bundle: .module)
        case .dinner:    String(localized: "dinner", bundle: .module)
        case .late:      String(localized: "lateSnack", bundle: .module)
        }
    }
}

struct MealItemRow: View {
    let item: MealItem
    let food: FoodItem?

    private var title: String {
        if item.isQuickAdd {
            return item.quickName ?? String(localized: "quickAdd", bundle: .module)
        }
        // A deleted food: the name written on the item when it was deleted.
        return food?.name ?? item.quickName ?? String(localized: "unknownFood", bundle: .module)
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                if item.isQuickAdd {
                    Label(String(localized: "quickAdd", bundle: .module), systemImage: "bolt.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if let food {
                    Text(FoodNutritionMath.formatAmountLine(
                        food, storedQuantity: item.amount, language: currentUnitLanguage()))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text("\(FoodNutritionMath.roundedInt(item.kcal)) \(String(localized: "kcal", bundle: .module))")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}
