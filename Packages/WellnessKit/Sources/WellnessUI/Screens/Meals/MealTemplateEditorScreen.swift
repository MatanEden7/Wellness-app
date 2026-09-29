import SwiftUI
import WellnessModels
import WellnessStores
import WellnessDomain

public struct MealTemplateEditorScreen: View {
    @Environment(MealFeatureStore.self) private var mealStore
    @Environment(\.dismiss) private var dismiss

    let editingTemplateId: String?

    @State private var name = ""
    @State private var descriptionText = ""
    @State private var items: [MealTemplateItem] = []
    @State private var showFoodSelector = false
    @State private var isSaving = false
    @State private var saveFailed = false
    /// The stored template when editing; the edit starts from it so `origin`,
    /// `isFavorite` and `createdAt` survive (DATA-3).
    @State private var loadedTemplate: MealTemplate?
    @State private var didLoad = false

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var isNew: Bool { editingTemplateId == nil }

    public init(templateId: String? = nil) {
        self.editingTemplateId = templateId
    }

    public var body: some View {
        Form {
            Section {
                TextField(String(localized: "templateName", bundle: .module), text: $name)
                TextField(String(localized: "descriptionOptional", bundle: .module), text: $descriptionText, axis: .vertical)
                    .lineLimit(2...4)
            }

            Section {
                if items.isEmpty {
                    Text("noFoodsAdded", bundle: .module)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(items) { item in
                        templateItemRow(item)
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
            } header: {
                Text("foods", bundle: .module)
            }

            let macros = computeTotals()
            Section {
                LabeledContent(String(localized: "calories", bundle: .module), value: "\(FoodNutritionMath.roundedInt(macros.kcal)) \(String(localized: "kcal", bundle: .module))")
                LabeledContent(String(localized: "protein", bundle: .module), value: gramsValue(macros.protein.rounded()))
                LabeledContent(String(localized: "carbs", bundle: .module), value: gramsValue(macros.carbs.rounded()))
                LabeledContent(String(localized: "fat", bundle: .module), value: gramsValue(macros.fat.rounded()))
            } header: {
                Text("totalNutrition", bundle: .module)
            }
        }
        .navigationTitle(Text(isNew
            ? String(localized: "newTemplate", bundle: .module)
            : String(localized: "editTemplate", bundle: .module)))
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button { Task { await save() } } label: { Text("save", bundle: .module) }
                    .disabled(trimmedName.isEmpty || isSaving)
            }
        }
        .alert(Text("somethingWentWrong", bundle: .module), isPresented: $saveFailed) {
            Button { } label: { Text("ok", bundle: .module) }
        } message: {
            Text("saveFailed", bundle: .module)
        }
        .sheet(isPresented: $showFoodSelector) {
            NavigationStack {
                FoodSelectorSheet { mealItem in
                    let tItem = MealTemplateItem(
                        id: UUID().uuidString,
                        templateId: editingTemplateId ?? "",
                        foodId: mealItem.foodId,
                        amount: mealItem.amount
                    )
                    items.append(tItem)
                }
            }
        }
        .task {
            await mealStore.loadFoods()
            guard !didLoad else { return }
            if mealStore.mealTemplates.isEmpty { await mealStore.loadTemplates() }
            didLoad = true
            if let id = editingTemplateId,
               let template = mealStore.mealTemplates.first(where: { $0.id == id }) {
                loadedTemplate = template
                name = template.name
                descriptionText = template.description ?? ""
                items = template.items
            }
        }
    }

    @ViewBuilder
    private func templateItemRow(_ item: MealTemplateItem) -> some View {
        let food = mealStore.food(byId: item.foodId)
        HStack {
            Text(food?.name ?? String(localized: "unknownFood", bundle: .module))
            Spacer()
            if let food {
                Text(FoodNutritionMath.formatAmountLine(
                    food, storedQuantity: item.amount, language: currentUnitLanguage()))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func computeTotals() -> NutritionMacros {
        var total = NutritionMacros.zero
        for item in items {
            if let food = mealStore.food(byId: item.foodId) {
                let m = FoodNutritionMath.computeMacros(food, storedQuantity: item.amount)
                total.kcal += m.kcal
                total.protein += m.protein
                total.carbs += m.carbs
                total.fat += m.fat
            }
        }
        return total
    }

    private func save() async {
        guard !isSaving else { return }        // double-tap guard (DATA-12)
        isSaving = true
        defer { isSaving = false }
        let templateId = editingTemplateId ?? UUID().uuidString
        let updatedItems = items.map { item in
            var copy = item
            copy.templateId = templateId
            return copy
        }
        let trimmedDescription = descriptionText.trimmingCharacters(in: .whitespacesAndNewlines)
        var template = loadedTemplate ?? MealTemplate(id: templateId, name: trimmedName, origin: .user)
        template.name = trimmedName
        template.description = trimmedDescription.isEmpty ? nil : trimmedDescription
        template.updatedAt = .now
        template.items = updatedItems
        do {
            if isNew {
                try await mealStore.insertMealTemplate(template)
            } else {
                try await mealStore.updateMealTemplate(template)
            }
            dismiss()
        } catch {
            saveFailed = true
        }
    }
}
