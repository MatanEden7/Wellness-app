import SwiftUI
import WellnessModels
import WellnessStores
import WellnessServices

struct FoodEditorSheet: View {
    @Environment(MealFeatureStore.self) private var mealStore
    @Environment(\.dismiss) private var dismiss

    let existingFood: FoodItem?
    /// A new food prefilled from a scan (Q4); saved as new.
    private let draft: FoodItem?
    /// Called with the food once it is saved (the picker then logs it).
    private let onSaved: ((FoodItem) -> Void)?

    @State private var name = ""
    @State private var brand = ""
    @State private var unit: FoodServingUnit = .per100g
    @State private var kcalPerUnit: Double = 0
    @State private var proteinPerUnit: Double = 0
    @State private var carbsPerUnit: Double = 0
    @State private var fatPerUnit: Double = 0
    @State private var category: FoodCategory = .other
    @State private var tags: Set<FoodTag> = []
    @State private var barcode = ""
    @State private var notice: BarcodeNotice?
    @State private var scanning = false
    @State private var scannedCode: String?
    @State private var lookingUp = false
    @State private var isSaving = false
    @State private var saveFailed = false

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valuesAreValid: Bool {
        [kcalPerUnit, proteinPerUnit, carbsPerUnit, fatPerUnit].allSatisfy { $0.isFinite && $0 >= 0 }
    }

    private var isNew: Bool { existingFood == nil }

    init(food: FoodItem?) {
        self.existingFood = food
        self.draft = nil
        self.onSaved = nil
    }

    /// A new food from a scan: fields from `draft`, `notice` explains where they came from.
    init(draft: FoodItem, notice: BarcodeNotice?, onSaved: ((FoodItem) -> Void)? = nil) {
        self.existingFood = nil
        self.draft = draft
        self.onSaved = onSaved
        _notice = State(initialValue: notice)
    }

    var body: some View {
        Form {
            if let notice {
                Section {
                    Label { notice.text } icon: { Image(systemName: notice.systemImage) }
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("barcodeNotice")
                }
            }
            Section {
                TextField(String(localized: "foodName", bundle: .module), text: $name)
                TextField(String(localized: "brandOptional", bundle: .module), text: $brand)
                HStack {
                    TextField(String(localized: "barcode", bundle: .module), text: $barcode)
                        #if os(iOS)
                        .keyboardType(.numberPad)
                        #endif
                        .accessibilityIdentifier("barcodeField")
                    if lookingUp {
                        ProgressView()
                    } else {
                        Button { scanning = true } label: {
                            Image(systemName: "barcode.viewfinder")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(Text("scanBarcode", bundle: .module))
                        .accessibilityIdentifier("scanBarcodeButton")
                    }
                }
            }

            Section {
                Picker(String(localized: "unit", bundle: .module), selection: $unit) {
                    ForEach(FoodServingUnit.allCases, id: \.self) { u in
                        Text(servingUnitLabel(u)).tag(u)
                    }
                }
                Picker(String(localized: "category", bundle: .module), selection: $category) {
                    ForEach(FoodCategory.displayOrder, id: \.self) { cat in
                        Text(foodCategoryLabel(cat)).tag(cat)
                    }
                }
            } header: {
                Text("serving", bundle: .module)
            }

            Section {
                numberField(String(localized: "caloriesLabel", bundle: .module), value: $kcalPerUnit)
                numberField(String(localized: "protein", bundle: .module), value: $proteinPerUnit)
                numberField(String(localized: "carbs", bundle: .module), value: $carbsPerUnit)
                numberField(String(localized: "fat", bundle: .module), value: $fatPerUnit)
            } header: {
                Text("nutritionPerUnit", bundle: .module)
            }

            Section {
                ForEach(FoodTag.allergens, id: \.self) { tag in
                    Toggle(isOn: Binding(
                        get: { tags.contains(tag) },
                        set: { on in
                            if on { tags.insert(tag) }
                            else { tags.remove(tag) }
                        }
                    )) {
                        Text(allergenLabel(tag))
                    }
                }
            } header: {
                Text("allergenTags", bundle: .module)
            }

            if let existing = existingFood, !existing.isStarter {
                Section {
                    Button(role: .destructive) {
                        Task {
                            do {
                                try await mealStore.deleteFood(id: existing.id)
                                dismiss()
                            } catch {
                                saveFailed = true
                            }
                        }
                    } label: {
                        Text("deleteFood", bundle: .module)
                    }
                }
            }
        }
        .navigationTitle(Text(isNew
            ? String(localized: "newFood", bundle: .module)
            : String(localized: "editFood", bundle: .module)))
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button { dismiss() } label: { Text("cancel", bundle: .module) }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button { Task { await save() } } label: { Text("save", bundle: .module) }
                    .disabled(trimmedName.isEmpty || !valuesAreValid || isSaving)
            }
        }
        .sheet(isPresented: $scanning, onDismiss: {
            if let code = scannedCode {
                scannedCode = nil
                Task { await applyScan(code) }
            }
        }) {
            NavigationStack {
                BarcodeScannerSheet { scannedCode = $0 }
            }
        }
        .alert(Text("somethingWentWrong", bundle: .module), isPresented: $saveFailed) {
            Button { } label: { Text("ok", bundle: .module) }
        } message: {
            Text("saveFailed", bundle: .module)
        }
        .onAppear {
            if let f = existingFood ?? draft {
                name = f.name
                brand = f.brand ?? ""
                unit = FoodServingUnit.forKind(f.servingKind, legacy: f.unit)
                kcalPerUnit = f.kcalPerUnit
                proteinPerUnit = f.proteinPerUnit
                carbsPerUnit = f.carbsPerUnit
                fatPerUnit = f.fatPerUnit
                category = f.category
                tags = f.tags
                barcode = f.barcode ?? ""
            }
        }
    }

    /// Fills the editor from a scan made inside it (Q3 lookup order).
    private func applyScan(_ code: String) async {
        barcode = code
        lookingUp = true
        defer { lookingUp = false }
        switch await mealStore.lookUpBarcode(code) {
        case .foundLocally(let food):
            notice = food.id == existingFood?.id ? nil : .alreadySaved(food.name)
        case .foundOnline(let food):
            // Fill an empty new food; never overwrite what the user is editing.
            if isNew && trimmedName.isEmpty {
                name = food.name
                brand = food.brand ?? ""
                unit = .per100g
                kcalPerUnit = food.kcalPerUnit
                proteinPerUnit = food.proteinPerUnit
                carbsPerUnit = food.carbsPerUnit
                fatPerUnit = food.fatPerUnit
            }
            notice = .foundOnline
        case .notFound:
            notice = .notFound
        case .offline:
            notice = .offline
        }
    }

    private func allergenLabel(_ tag: FoodTag) -> String {
        switch tag {
        case .dairy:     String(localized: "onboardingExclusionsDairy", bundle: .module)
        case .gluten:    String(localized: "onboardingExclusionsGluten", bundle: .module)
        case .nuts:      String(localized: "onboardingExclusionsNuts", bundle: .module)
        case .eggs:      String(localized: "onboardingExclusionsEggs", bundle: .module)
        case .shellfish: String(localized: "onboardingExclusionsShellfish", bundle: .module)
        case .soy:       String(localized: "onboardingExclusionsSoy", bundle: .module)
        case .sesame:    String(localized: "onboardingExclusionsSesame", bundle: .module)
        default:         tag.rawValue.capitalized
        }
    }

    @ViewBuilder
    private func numberField(_ label: String, value: Binding<Double>) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField("0", value: value, format: .number)
                .frame(width: 80)
                .multilineTextAlignment(.trailing)
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
        }
    }

    private func save() async {
        guard !isSaving else { return }        // double-tap guard (DATA-12)
        isSaving = true
        defer { isSaving = false }
        let trimmedBrand = brand.trimmingCharacters(in: .whitespacesAndNewlines)
        let food = FoodItem(
            id: existingFood?.id ?? UUID().uuidString,
            name: trimmedName,
            brand: trimmedBrand.isEmpty ? nil : trimmedBrand,
            unit: unit.rawValue,
            kcalPerUnit: kcalPerUnit,
            proteinPerUnit: proteinPerUnit,
            carbsPerUnit: carbsPerUnit,
            fatPerUnit: fatPerUnit,
            isStarter: existingFood?.isStarter ?? false,
            tags: tags,
            category: category,
            createdAt: existingFood?.createdAt ?? .now,
            updatedAt: .now,
            barcode: Barcode.normalized(barcode)
        )
        do {
            if isNew {
                try await mealStore.insertFood(food)
            } else {
                try await mealStore.updateFood(food)
            }
            onSaved?(food)
            dismiss()
        } catch {
            saveFailed = true
        }
    }
}
