import SwiftUI
import WellnessModels
import WellnessStores
import WellnessDomain
import WellnessServices
import WellnessCatalog

struct FoodSelectorSheet: View {
    @Environment(MealFeatureStore.self) private var mealStore
    @Environment(\.dismiss) private var dismiss

    let onSelect: (MealItem) -> Void
    /// Quick multi-add: when set, "Select several" picks many foods, then one step
    /// with each portion adds them all (the caller saves them as one undoable step).
    var onSelectMany: (([MealItem]) -> Void)?
    /// "Repeat a past meal": when set, a past meal's items go to the caller in one
    /// step (one undo). `targetMealId` is the meal being filled (left out, its slot first).
    var onRepeatMeal: ((Meal) -> Void)?
    var targetMealId: String?
    /// Offer "Quick add" (calories without a food). Off for templates and plans,
    /// whose items must point at a real food.
    var allowsQuickAdd = false
    /// A food that must not be offered (a recipe's own food while editing it).
    var excludedFoodId: String?

    /// Fewer local matches than this and the picker offers to search online (L10).
    static let onlineOfferThreshold = 3

    @State private var searchText: String
    @State private var selectedCategory: FoodCategory?
    @State private var selectedFood: FoodItem?
    /// Foods added with "Add and keep adding" while the picker stayed open.
    @State private var addedWhileStaying = 0
    @State private var amount: Double = 100
    @State private var mealId = ""
    @State private var recent: [RecentFood] = []
    @State private var quickAdding = false
    // Barcode scan (Q4): scanner → lookup → amount (own food) or editor (new food).
    @State private var scanning = false
    @State private var scannedCode: String?
    @State private var lookingUp = false
    @State private var draft: ScannedFoodDraft?
    @State private var creatingRecipe = false
    @State private var selecting = false
    @State private var picks = FoodMultiPick()
    @State private var reviewing = false
    @State private var showingPastMeals: Bool
    /// Tests and the tour: open with this search typed and the online search started.
    private let startsOnlineSearch: Bool

    init(onSelect: @escaping (MealItem) -> Void, allowsQuickAdd: Bool = false,
         initialSearch: String? = nil, startsOnlineSearch: Bool = false,
         excludedFoodId: String? = nil, onSelectMany: (([MealItem]) -> Void)? = nil,
         preselected: [FoodItem] = [], startsReviewing: Bool = false,
         onRepeatMeal: ((Meal) -> Void)? = nil, targetMealId: String? = nil, startsOnPastMeals: Bool = false,
         openFood: FoodItem? = nil, openAmount: Double? = nil, addedCount: Int = 0) {
        self.onSelect = onSelect
        // Tests and the tour: open on a food's amount step / after foods were added.
        _selectedFood = State(initialValue: openFood)
        if let openFood { _amount = State(initialValue: openAmount ?? FoodMultiPick.defaultAmount(for: openFood)) }
        _addedWhileStaying = State(initialValue: addedCount)
        self.onSelectMany = onSelectMany
        self.onRepeatMeal = onRepeatMeal
        self.targetMealId = targetMealId
        _showingPastMeals = State(initialValue: startsOnPastMeals && onRepeatMeal != nil)
        // Tests and the tour: open with foods already picked (and the portions step shown).
        var initial = FoodMultiPick()
        for food in preselected { initial.toggle(food, amount: FoodMultiPick.defaultAmount(for: food)) }
        _picks = State(initialValue: initial)
        _selecting = State(initialValue: !preselected.isEmpty)
        _reviewing = State(initialValue: startsReviewing && !preselected.isEmpty)
        self.allowsQuickAdd = allowsQuickAdd
        self.startsOnlineSearch = startsOnlineSearch
        self.excludedFoodId = excludedFoodId
        _searchText = State(initialValue: initialSearch ?? "")
    }

    var body: some View {
        Group {
            if quickAdding {
                QuickAddForm(onAdd: onSelect, onBack: { quickAdding = false })
            } else if showingPastMeals, let onRepeatMeal {
                PastMealsView(targetMealId: targetMealId, onBack: { showingPastMeals = false }) { meal in
                    onRepeatMeal(meal)
                    dismiss()
                }
            } else if reviewing {
                MultiAddReviewView(picks: $picks, onBack: { reviewing = false }, onAdd: addAll)
            } else if let food = selectedFood {
                amountView(food: food)
            } else {
                foodListView
            }
        }
        .navigationTitle(Text("addFood", bundle: .module))
        .task {
            // Opened from a long-press before Meals loaded the catalog: load it here
            // rather than show an empty list.
            if mealStore.foods.isEmpty { await mealStore.loadFoods() }
            if mealStore.recipes.isEmpty { await mealStore.loadTemplates() }
            recent = await mealStore.recentFoods()
            if let online = mealStore.onlineSearch {
                // A new picker starts at the offer; with `startsOnlineSearch` it goes
                // straight online (tests / tour), keeping a search already shown.
                if startsOnlineSearch {
                    if !online.isActive { online.start(searchText) }
                } else {
                    online.reset()
                }
            }
            #if DEBUG
            if let code = DebugBarcode.fakeScan { await handleScan(code) }
            // `--fake-online-search <text>`: typed and sent to the DEBUG searcher.
            if let query = DebugFoodSearch.query, searchText.isEmpty {
                searchText = query
                mealStore.onlineSearch?.start(query)
            }
            #endif
        }
        .onChange(of: searchText) { _, text in
            mealStore.onlineSearch?.textChanged(text)
        }
        .sheet(isPresented: $scanning, onDismiss: {
            if let code = scannedCode {
                scannedCode = nil
                Task { await handleScan(code) }
            }
        }) {
            NavigationStack {
                BarcodeScannerSheet { scannedCode = $0 }
            }
        }
        .sheet(item: $draft) { draft in
            NavigationStack {
                FoodEditorSheet(draft: draft.food, notice: draft.notice) { saved in
                    open(saved)
                }
            }
        }
        .sheet(isPresented: $creatingRecipe) {
            NavigationStack {
                RecipeEditorScreen(recipeId: nil) { saved in open(saved) }
            }
        }
        .overlay {
            if lookingUp {
                ProgressView { Text("barcodeLookingUp", bundle: .module) }
                    .padding()
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                // After "Add and keep adding" the foods are already in: closing is "Done".
                Button { dismiss() } label: {
                    addedWhileStaying > 0 ? Text("done", bundle: .module) : Text("cancel", bundle: .module)
                }
                .accessibilityIdentifier("foodPickerClose")
            }
        }
    }

    private var foodListView: some View {
        List {
            if addedWhileStaying > 0 {
                Section {
                    Label {
                        Text("addedKeepAdding \(addedWhileStaying)", bundle: .module)
                    } icon: {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                    .accessibilityIdentifier("addedKeepAddingLine")
                }
            }
            if searchText.isEmpty {
                Section {
                    Button { scanning = true } label: {
                        Label(String(localized: "scanBarcode", bundle: .module), systemImage: "barcode.viewfinder")
                    }
                    .accessibilityIdentifier("scanBarcodeRow")
                    if allowsQuickAdd {
                        Button { quickAdding = true } label: {
                            Label(String(localized: "quickAdd", bundle: .module), systemImage: "bolt.fill")
                        }
                        .accessibilityIdentifier("quickAddButton")
                    }
                    if offersRecipe { createRecipeRow }
                    if onRepeatMeal != nil {
                        Button { showingPastMeals = true } label: {
                            Label(String(localized: "repeatPastMeal", bundle: .module),
                                  systemImage: "arrow.counterclockwise")
                        }
                        .accessibilityIdentifier("repeatPastMealRow")
                    }
                }
            }
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        FilterChip(label: String(localized: "allCategories", bundle: .module), isSelected: selectedCategory == nil) {
                            selectedCategory = nil
                        }
                        ForEach(FoodCategory.displayOrder, id: \.self) { cat in
                            FilterChip(label: categoryLabel(cat), isSelected: selectedCategory == cat) {
                                selectedCategory = cat
                            }
                        }
                    }
                    .padding(.horizontal)
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            // Recent foods open at the amount used last time.
            if searchText.isEmpty && selectedCategory == nil && !recentFoods.isEmpty {
                Section {
                    ForEach(recentFoods, id: \.food.id) { entry in
                        Button {
                            if selecting {
                                togglePick(entry.food, lastStored: entry.lastAmount)
                            } else {
                                amount = FoodMultiPick.startingAmount(for: entry.food, lastStored: entry.lastAmount,
                                                                      fallback: defaultAmount(for: entry.food))
                                selectedFood = entry.food
                            }
                        } label: {
                            pickableRow(entry.food) { FoodRow(food: entry.food) }
                        }
                        .tint(.primary)
                        .accessibilityAddTraits(selecting && picks.contains(entry.food.id) ? .isSelected : [])
                    }
                } header: {
                    Text("recent", bundle: .module)
                }
            }

            Section {
                ForEach(filteredFoods) { food in
                    Button {
                        if selecting {
                            togglePick(food, lastStored: mealStore.foodUsage.lastAmounts[food.id])
                        } else {
                            // The portion logged last time, as from Recent.
                            amount = MealLoggingDefaults.startingAmount(for: food, usage: mealStore.foodUsage,
                                                                        fallback: defaultAmount(for: food))
                            selectedFood = food
                        }
                    } label: {
                        pickableRow(food) { FoodRow(food: food, highlight: searchText) }
                    }
                    .tint(.primary)
                    .accessibilityAddTraits(selecting && picks.contains(food.id) ? .isSelected : [])
                }
            }

            // Nothing local: the ways on, with the typed text carried over.
            if !searchText.isEmpty && filteredFoods.isEmpty {
                noMatchesSection
            }

            // Searching for a home-cooked dish that isn't there: build it (L11).
            if !searchText.isEmpty && offersRecipe {
                Section { createRecipeRow }
            }

            if let online = mealStore.onlineSearch, showsOnlineSearch(online) {
                OnlineFoodSearchSection(
                    search: online, text: searchText,
                    onPick: { product in Task { await pick(product) } },
                    onCreate: createFromSearch,
                    // The no-matches section already offers "create" when nothing is local.
                    showsCreate: !filteredFoods.isEmpty)
            }
        }
        .searchable(text: $searchText, prompt: Text("searchFoods", bundle: .module))
        .safeAreaInset(edge: .bottom) {
            if selecting && !picks.isEmpty {
                // One centered action: on to the portions of everything picked.
                Button { reviewing = true } label: {
                    Text("multiAddReview \(picks.count)", bundle: .module)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal)
                .padding(.bottom, 8)
                .accessibilityIdentifier("multiAddReview")
            }
        }
        .toolbar {
            if onSelectMany != nil {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        selecting.toggle()
                        if !selecting { picks = FoodMultiPick() }
                    } label: {
                        if selecting {
                            Text("multiSelectCancel", bundle: .module)
                        } else {
                            Label(String(localized: "multiSelectStart", bundle: .module), systemImage: "checklist")
                        }
                    }
                    .accessibilityIdentifier("multiSelectToggle")
                }
            }
            // Beside the search field: scan instead of typing.
            ToolbarItem(placement: .primaryAction) {
                Button { scanning = true } label: {
                    Label(String(localized: "scanBarcode", bundle: .module), systemImage: "barcode.viewfinder")
                }
                .disabled(lookingUp)
                .accessibilityIdentifier("scanBarcodeButton")
            }
        }
    }

    /// No local food matches the search: create a food with the text as its name,
    /// look the text up as a barcode when it is one (else open the scanner), or clear
    /// the search. Form-like rows, leading-aligned (docs/UI_ALIGNMENT.md).
    private var noMatchesSection: some View {
        let typed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let code = Barcode.normalized(typed)
        return Section {
            Button(action: createFromSearch) {
                Label { Text("foodSearchCreateNamed \(typed)", bundle: .module) } icon: {
                    Image(systemName: "plus.circle")
                }
            }
            .accessibilityIdentifier("foodSearchCreate")
            Button {
                if let code { Task { await handleScan(code) } } else { scanning = true }
            } label: {
                if let code {
                    Label { Text("foodSearchLookUpBarcode \(code)", bundle: .module) } icon: {
                        Image(systemName: "barcode")
                    }
                } else {
                    Label(String(localized: "scanBarcode", bundle: .module), systemImage: "barcode.viewfinder")
                }
            }
            .disabled(lookingUp)
            .accessibilityIdentifier("foodSearchScan")
            Button { searchText = "" } label: {
                Label { Text("foodSearchClear", bundle: .module) } icon: { Image(systemName: "xmark.circle") }
            }
            .accessibilityIdentifier("foodSearchClear")
        } header: {
            Text("foodSearchNoMatches \(typed)", bundle: .module)
                .textCase(nil)
                .accessibilityIdentifier("foodSearchNoMatches")
        }
    }

    /// "Create recipe" is offered when logging, not while picking a recipe's own
    /// ingredients (no recipe inside its own editor).
    private var offersRecipe: Bool { excludedFoodId == nil }

    private var createRecipeRow: some View {
        Button { creatingRecipe = true } label: {
            Label(String(localized: "createRecipe", bundle: .module), systemImage: "frying.pan")
        }
        .accessibilityIdentifier("createRecipeRow")
    }

    /// Own food → its amount screen (one tap adds it). Found online → the editor
    /// prefilled for review; not found / offline → the editor with only the barcode.
    private func handleScan(_ code: String) async {
        lookingUp = true
        let result = await mealStore.lookUpBarcode(code)
        lookingUp = false
        switch result {
        case .foundLocally(let food):
            open(food)
        case .foundOnline(let food):
            draft = ScannedFoodDraft(food: food, notice: .foundOnline)
        case .notFound(let code), .offline(let code):
            let empty = FoodNutritionMath.per100gFood(
                id: UUID().uuidString, name: "", brand: nil, barcode: code,
                kcal: nil, protein: nil, carbs: nil, fat: nil, now: .now)
            if case .offline = result {
                draft = ScannedFoodDraft(food: empty, notice: .offline)
            } else {
                draft = ScannedFoodDraft(food: empty, notice: .notFound)
            }
        }
    }

    /// The online offer shows under few or no local matches; once started it stays
    /// while the text changes (the local list may grow past the threshold).
    private func showsOnlineSearch(_ online: OnlineFoodSearch) -> Bool {
        guard !searchText.isEmpty else { return false }
        return online.isActive
            || (filteredFoods.count < Self.onlineOfferThreshold && OnlineFoodSearch.canSearch(searchText))
    }

    /// An online product: one of the user's foods with its barcode → its amount
    /// screen; otherwise the editor prefilled for review, saved as the user's food.
    private func pick(_ product: OnlineFoodProduct) async {
        switch await mealStore.foodForOnlineProduct(product) {
        case .foundLocally(let food):
            open(food)
        case .foundOnline(let food):
            draft = ScannedFoodDraft(food: food, notice: product.isComplete ? .foundOnline : .foundOnlineIncomplete)
        case .notFound, .offline:
            break   // not returned for a picked product
        }
    }

    /// "Create a food": the editor with the search text as the name.
    private func createFromSearch() {
        let food = FoodNutritionMath.per100gFood(
            id: UUID().uuidString, name: searchText.trimmingCharacters(in: .whitespacesAndNewlines),
            brand: nil, barcode: nil, kcal: nil, protein: nil, carbs: nil, fat: nil, now: .now)
        draft = ScannedFoodDraft(food: food, notice: nil)
    }

    /// Selection mode: a checkmark before the row (leading, so on the right in Hebrew).
    @ViewBuilder
    private func pickableRow<Row: View>(_ food: FoodItem, @ViewBuilder row: () -> Row) -> some View {
        if selecting {
            HStack(spacing: 12) {
                Image(systemName: picks.contains(food.id) ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(picks.contains(food.id) ? Color.accentColor : Color.secondary)
                    .accessibilityHidden(true)   // the row says "selected" as a trait
                row()
            }
        } else {
            row()
        }
    }

    /// Picks or un-picks a food, starting at the portion used last time.
    private func togglePick(_ food: FoodItem, lastStored: Double?) {
        picks.toggle(food, amount: FoodMultiPick.startingAmount(
            for: food, lastStored: lastStored, fallback: defaultAmount(for: food)))
    }

    /// Every pick as a meal item, handed over in one call; the caller saves them as
    /// one step (and one undo).
    private func addAll() {
        guard picks.canAdd, let onSelectMany else { return }
        onSelectMany(picks.mealItems(mealId: mealId) { UUID().uuidString })
        dismiss()
    }

    /// Opens a food's amount screen at the amount used last time, else the default.
    private func open(_ food: FoodItem) {
        let last = recent.first { $0.foodId == food.id }?.lastAmount ?? mealStore.foodUsage.lastAmounts[food.id]
        amount = FoodMultiPick.startingAmount(for: food, lastStored: last, fallback: defaultAmount(for: food))
        quickAdding = false
        selectedFood = food
    }

    private func amountView(food: FoodItem) -> some View {
        let macros = FoodNutritionMath.computeMacrosFromDisplay(food, displayQuantity: amount)
        return Form {
            Section {
                HStack {
                    Text(food.name)
                        .font(.headline)
                    Spacer()
                    if let brand = food.brand {
                        Text(brand)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Section {
                HStack {
                    TextField(String(localized: "amount", bundle: .module), value: $amount, format: .number)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .frame(width: 100)
                    Text(FoodNutritionMath.localizedUnit(
                        language: currentUnitLanguage(), unit: FoodNutritionMath.displayUnitLabel(food)))
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 12) {
                    ForEach(quickAmounts(for: food), id: \.self) { q in
                        Button("\(FoodNutritionMath.roundedInt(q))") { amount = q }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                }
                // A weighed recipe is logged in grams; one tap fills one serving.
                if let grams = servingGrams(for: food) {
                    Button {
                        amount = grams.rounded()
                    } label: {
                        Text("recipeOneServing", bundle: .module)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .accessibilityIdentifier("recipeOneServing")
                }
            } header: {
                Text("amount", bundle: .module)
            }
            // Tzameret household measures (slice, cup, spoon…) for per-100 g foods.
            if food.servingKind == .per100g {
                HouseholdMeasureSection(measures: Catalog.householdMeasures(forFoodId: food.id),
                                        grams: $amount)
                    .id(food.id)
            }
            Section {
                LabeledContent(String(localized: "calories", bundle: .module), value: "\(FoodNutritionMath.roundedInt(macros.kcal)) \(String(localized: "kcal", bundle: .module))")
                LabeledContent(String(localized: "protein", bundle: .module), value: gramsValue(macros.protein.rounded()))
                LabeledContent(String(localized: "carbs", bundle: .module), value: gramsValue(macros.carbs.rounded()))
                LabeledContent(String(localized: "fat", bundle: .module), value: gramsValue(macros.fat.rounded()))
            } header: {
                Text("nutrition", bundle: .module)
            } footer: {
                FoodSourceCredit(foodId: food.id)
            }
            Section {
                Button {
                    onSelect(item(for: food))
                    dismiss()
                } label: {
                    Text("addToMeal", bundle: .module)
                }
                .frame(maxWidth: .infinity)
                // A 0 (or negative / non-finite) amount must not add an item (UI-11).
                .disabled(!(amount.isFinite && amount > 0))
                .accessibilityIdentifier("addToMeal")
                // Add-and-stay: back to the list for the next food, no reopening.
                Button {
                    onSelect(item(for: food))
                    addedWhileStaying += 1
                    selectedFood = nil
                    searchText = ""
                    AccessibilityNotification.Announcement(
                        String(localized: "addedKeepAdding \(addedWhileStaying)", bundle: .module)).post()
                } label: {
                    Text("addAndKeepAdding", bundle: .module)
                }
                .frame(maxWidth: .infinity)
                .disabled(!(amount.isFinite && amount > 0))
                .accessibilityIdentifier("addAndKeepAdding")
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button { selectedFood = nil } label: {
                    Label(String(localized: "back", bundle: .module), systemImage: "chevron.backward")
                }
            }
        }
    }

    /// The meal item for `food` at the amount on screen.
    private func item(for food: FoodItem) -> MealItem {
        let stored = FoodNutritionMath.storedQuantity(food, displayQuantity: amount)
        let m = FoodNutritionMath.computeMacros(food, storedQuantity: stored)
        return MealItem(
            id: UUID().uuidString, mealId: mealId,
            foodId: food.id, amount: stored,
            kcal: m.kcal, protein: m.protein,
            carbs: m.carbs, fat: m.fat
        )
    }

    private var recentFoods: [(food: FoodItem, lastAmount: Double)] {
        recent.compactMap { r in mealStore.food(byId: r.foodId).map { ($0, r.lastAmount) } }
    }

    /// Best match first (indexed, Hebrew-normalised — L5); own foods first when empty.
    private var filteredFoods: [FoodItem] {
        var result = mealStore.searchFoods(searchText)
        if let excludedFoodId { result = result.filter { $0.id != excludedFoodId } }
        if let cat = selectedCategory {
            result = result.filter { $0.category == cat }
        }
        return result
    }

    /// Grams in one serving of a weighed recipe; nil for anything else.
    private func servingGrams(for food: FoodItem) -> Double? {
        guard Recipe.isRecipeId(food.id), let recipe = mealStore.recipe(byId: food.id) else { return nil }
        return FoodNutritionMath.recipeServingGrams(recipe)
    }

    private func defaultAmount(for food: FoodItem) -> Double {
        if let grams = servingGrams(for: food) { return grams.rounded() }
        return switch food.servingKind {
        case .per100g: 100
        case .perGram: 100
        case .perMl:   250
        case .perOz:   4
        case .perCount: 1
        }
    }

    private func quickAmounts(for food: FoodItem) -> [Double] {
        switch food.servingKind {
        case .per100g:  [50, 100, 150, 200]
        case .perGram:  [50, 100, 150, 200]
        case .perMl:    [100, 200, 250, 500]
        case .perOz:    [1, 2, 4, 8]
        case .perCount: [1, 2, 3, 4]
        }
    }

    private func categoryLabel(_ cat: FoodCategory) -> String {
        foodCategoryLabel(cat)
    }
}

struct FoodRow: View {
    @Environment(\.wellnessTheme) private var theme
    let food: FoodItem
    /// The search text: its matches are highlighted in the name.
    var highlight: String = ""

    /// Nutrition shown for a sensible reference amount (100 g / 100 ml / 1 piece),
    /// not the raw per-unit numbers: per-ml foods store ~0.4 kcal/ml, which the old
    /// `Int()` truncation displayed as "0 kcal/ml" (UI-3).
    private var reference: (macros: NutritionMacros, label: String) {
        let stored: Double = switch food.servingKind {
        case .per100g: 1
        case .perGram, .perMl: 100
        case .perOz, .perCount: 1
        }
        return (
            FoodNutritionMath.computeMacros(food, storedQuantity: stored),
            FoodNutritionMath.formatAmountLine(food, storedQuantity: stored, language: currentUnitLanguage())
        )
    }

    var body: some View {
        let ref = reference
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(FoodResultText.highlightedName(food.name, query: highlight))
                    .font(.body)
                    .lineLimit(2)
                Spacer()
                Text(FoodResultText.servingLine(amount: ref.label, kcal: ref.macros.kcal))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
            HStack(spacing: 12) {
                if let brand = food.brand, !brand.isEmpty {
                    Text(brand)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                MacroLabel(value: ref.macros.protein, label: "macroP", color: theme.protein)
                MacroLabel(value: ref.macros.carbs, label: "macroC", color: theme.carbs)
                MacroLabel(value: ref.macros.fat, label: "macroF", color: theme.fat)
            }
            .font(.caption2)
        }
        .padding(.vertical, 2)
        // One VoiceOver stop per result: name (and brand), then the nutrition in words.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(FoodResultText.accessibilityLabel(name: food.name, brand: food.brand))
        .accessibilityValue(FoodResultText.accessibilityValue(
            kind: food.servingKind, amountLine: ref.label, macros: ref.macros))
        .accessibilityAddTraits(.isButton)
    }
}

struct FilterChip: View {
    let label: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.caption)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isSelected ? Color.accentColor : Color.secondary.opacity(0.2))
                .foregroundStyle(isSelected ? .white : .primary)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
