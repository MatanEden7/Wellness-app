import SwiftUI
import CoreGraphics
import WellnessDomain
import WellnessModels
import WellnessStores
import WellnessServices

struct FoodEditorSheet: View {
    @Environment(MealFeatureStore.self) private var mealStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.laterFeatures) private var laterFeatures
    @Environment(\.labelTextReader) private var labelReader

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
    @State private var capturingLabel = false
    @State private var capturedLabel: CGImage?
    @State private var readingLabel = false
    @State private var labelPer100ml = false
    /// A read label waiting for the user's check before it fills the food.
    @State private var labelReview: LabelReviewItem?
    /// Per 100 g foods: the values are typed as on the label, per 100 g or per one
    /// serving of `servingGrams` (saved per 100 g either way).
    @State private var entryPerServing = false
    @State private var servingGrams: Double = 0
    /// Saved foods that look like this new one (same name or one typo away).
    @State private var similarFoods: [FoodItem] = []
    @State private var deleteCheck: FoodUse?
    @State private var confirmingDelete = false
    @State private var deleteBlocked = false
    /// Tests and the tour: read this label picture as soon as the editor opens.
    private var autoReadLabel: CGImage?

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valuesAreValid: Bool {
        [kcalPerUnit, proteinPerUnit, carbsPerUnit, fatPerUnit].allSatisfy { $0.isFinite && $0 >= 0 }
            && (!usesServingEntry || (servingGrams.isFinite && servingGrams > 0))
    }

    /// Typing per serving applies to per-100 g foods only.
    private var usesServingEntry: Bool { entryPerServing && unit == .per100g }

    /// A typed value as saved: per 100 g when typed per serving.
    private func saved(_ value: Double) -> Double {
        guard usesServingEntry else { return value }
        return FoodNutritionMath.per100g(fromServing: value, servingGrams: servingGrams) ?? value
    }

    /// The macros' calories when the typed calories are more than 15 % off.
    private var kcalMismatch: Double? {
        FoodNutritionMath.kcalMismatch(kcal: kcalPerUnit, protein: proteinPerUnit,
                                       carbs: carbsPerUnit, fat: fatPerUnit)
    }

    private var isNew: Bool { existingFood == nil }

    init(food: FoodItem?) {
        self.existingFood = food
        self.draft = nil
        self.onSaved = nil
    }

    /// A new food from a scan: fields from `draft`, `notice` explains where they came from.
    init(draft: FoodItem, notice: BarcodeNotice?, onSaved: ((FoodItem) -> Void)? = nil,
         autoReadLabel: CGImage? = nil, servingGrams: Double? = nil) {
        self.existingFood = nil
        self.draft = draft
        self.onSaved = onSaved
        self.autoReadLabel = autoReadLabel
        _notice = State(initialValue: notice)
        self.initialServingGrams = servingGrams
    }

    /// Tests and the tour: open typing per serving of this many grams (the draft's
    /// values are then read as per serving).
    private var initialServingGrams: Double?

    /// "Photograph the nutrition label" (Q5): built in, a new food, after a barcode
    /// lookup that found nothing (or no answer), and something can read text.
    private var offersLabelPhoto: Bool {
        laterFeatures.labelScan && isNew && labelReader != nil && (notice?.offersLabelPhoto ?? false)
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
            if offersLabelPhoto {
                Section {
                    Button { startLabelPhoto() } label: {
                        HStack {
                            Label { Text("labelScanButton", bundle: .module) } icon: { Image(systemName: "camera.viewfinder") }
                            if readingLabel {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(readingLabel)
                    .accessibilityIdentifier("labelScanButton")
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        if labelPer100ml { Text("labelPer100ml", bundle: .module) }
                        Text("labelScanFooter", bundle: .module)
                    }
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

            if isNew && !similarFoods.isEmpty {
                similarFoodsSection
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
                if unit == .per100g {
                    Picker(String(localized: "labelValuesAre", bundle: .module), selection: entryModeBinding) {
                        Text("entryPer100g", bundle: .module).tag(false)
                        Text("entryPerServing", bundle: .module).tag(true)
                    }
                    .accessibilityIdentifier("entryModePicker")
                    if entryPerServing {
                        numberField(String(localized: "servingSizeGrams", bundle: .module), value: $servingGrams)
                            .accessibilityIdentifier("servingGramsField")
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
                usesServingEntry ? Text("nutritionPerServing", bundle: .module) : Text("nutritionPerUnit", bundle: .module)
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if let expected = kcalMismatch {
                        Label {
                            Text("kcalMismatchWarning \(FoodNutritionMath.roundedInt(expected))", bundle: .module)
                        } icon: {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("kcalMismatchWarning")
                    }
                    if usesServingEntry, servingGrams > 0 {
                        Text("per100gEquals \(FoodNutritionMath.roundedInt(saved(kcalPerUnit)))", bundle: .module)
                            .accessibilityIdentifier("per100gEquals")
                    }
                    FoodSourceCredit(foodId: existingFood?.id)
                }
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
                        Task { await checkDelete(existing) }
                    } label: {
                        Text("deleteFood", bundle: .module)
                    }
                    .accessibilityIdentifier("deleteFoodButton")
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
        .sheet(isPresented: $capturingLabel, onDismiss: {
            if let image = capturedLabel {
                capturedLabel = nil
                Task { await readLabel(image) }
            }
        }) {
            LabelCaptureSheet { capturedLabel = $0 }
        }
        .task {
            if let autoReadLabel { await readLabel(autoReadLabel) }
        }
        .sheet(item: $labelReview) { item in
            NavigationStack {
                LabelReviewView(reading: item.reading, onUse: applyLabel) { labelReview = nil }
            }
        }
        .confirmationDialog(Text("deleteFoodConfirmTitle", bundle: .module), isPresented: $confirmingDelete,
                            titleVisibility: .visible) {
            Button(role: .destructive) {
                Task { await delete() }
            } label: { Text("deleteFood", bundle: .module) }
            Button(role: .cancel) { } label: { Text("cancel", bundle: .module) }
        } message: {
            if (deleteCheck?.loggedItems ?? 0) > 0 {
                Text("deleteFoodKeepsLogged", bundle: .module)
            }
        }
        .alert(Text("cantDeleteFoodTitle", bundle: .module), isPresented: $deleteBlocked) {
            Button { } label: { Text("ok", bundle: .module) }
        } message: {
            Text("deleteFoodUsedInTemplates \(deleteCheck?.templates ?? 0)", bundle: .module)
        }
        .onChange(of: trimmedName) { refreshSimilar() }
        .onChange(of: brand) { refreshSimilar() }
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
            if let grams = initialServingGrams, grams > 0 {
                servingGrams = grams
                entryPerServing = true
            }
            refreshSimilar()
        }
    }

    /// Switching how label values are typed converts what is already typed, so the
    /// food stays the same (when a serving size is known).
    private var entryModeBinding: Binding<Bool> {
        Binding(get: { entryPerServing }, set: { perServing in
            guard perServing != entryPerServing else { return }
            if servingGrams > 0 {
                let convert: (Double) -> Double = perServing
                    ? { FoodNutritionMath.perServing(fromPer100g: $0, servingGrams: servingGrams) ?? $0 }
                    : { FoodNutritionMath.per100g(fromServing: $0, servingGrams: servingGrams) ?? $0 }
                kcalPerUnit = convert(kcalPerUnit)
                proteinPerUnit = convert(proteinPerUnit)
                carbsPerUnit = convert(carbsPerUnit)
                fatPerUnit = convert(fatPerUnit)
            }
            entryPerServing = perServing
        })
    }

    private var similarFoodsSection: some View {
        Section {
            ForEach(similarFoods) { food in
                if let onSaved {
                    Button {
                        onSaved(food)
                        dismiss()
                    } label: { similarRow(food) }
                    .tint(.primary)
                    .accessibilityHint(Text("useSimilarFoodHint", bundle: .module))
                } else {
                    similarRow(food)
                }
            }
        } header: {
            Text("similarFoodsTitle", bundle: .module)
        } footer: {
            Text("similarFoodsFooter", bundle: .module)
        }
        .accessibilityIdentifier("similarFoods")
    }

    /// The same row as in search (name, brand, serving and kcal).
    private func similarRow(_ food: FoodItem) -> some View {
        FoodRow(food: food)
    }

    private func refreshSimilar() {
        guard isNew else { return }
        let found = mealStore.similarFoods(toName: trimmedName, brand: brand)
        if found.map(\.id) != similarFoods.map(\.id) { similarFoods = found }
    }

    /// Delete asks first: it is blocked while a template or recipe uses the food;
    /// otherwise a confirmation that logged meals keep their values.
    private func checkDelete(_ food: FoodItem) async {
        do {
            let use = try await mealStore.use(ofFood: food.id)
            deleteCheck = use
            if use.canDelete { confirmingDelete = true } else { deleteBlocked = true }
        } catch {
            saveFailed = true
        }
    }

    private func delete() async {
        guard let existing = existingFood else { return }
        do {
            try await mealStore.deleteCustomFood(id: existing.id)
            dismiss()
        } catch {
            saveFailed = true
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

    private func startLabelPhoto() {
        #if DEBUG
        // No camera in the simulator: `--fake-label` reads a drawn sample label.
        if DebugLabel.isOn, let sample = DebugLabel.sampleImage() {
            Task { await readLabel(sample) }
            return
        }
        #endif
        capturingLabel = true
    }

    /// Reads the label on the device and fills the values it found (per 100 g);
    /// values it didn't find are left as they are for the user to type.
    private func readLabel(_ image: CGImage) async {
        guard let labelReader, !readingLabel else { return }
        readingLabel = true
        defer { readingLabel = false }
        let lines = (try? await labelReader.lines(in: image)) ?? []
        let reading = NutritionLabelParser.parse(lines: lines)
        guard !reading.isEmpty else {
            notice = .labelNotRead
            return
        }
        labelReview = LabelReviewItem(reading: reading)
    }

    /// The checked values into the food (per 100 g).
    private func applyLabel(_ reading: NutritionLabelReading) {
        labelReview = nil
        unit = .per100g
        entryPerServing = false
        if let v = reading.kcal { kcalPerUnit = v }
        if let v = reading.protein { proteinPerUnit = v }
        if let v = reading.carbs { carbsPerUnit = v }
        if let v = reading.fat { fatPerUnit = v }
        labelPer100ml = reading.isPer100ml
        notice = .labelRead(reading.foundCount)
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
            kcalPerUnit: saved(kcalPerUnit),
            proteinPerUnit: saved(proteinPerUnit),
            carbsPerUnit: saved(carbsPerUnit),
            fatPerUnit: saved(fatPerUnit),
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

/// A read label shown for review (a sheet item).
struct LabelReviewItem: Identifiable {
    let id = UUID()
    let reading: NutritionLabelReading
}
