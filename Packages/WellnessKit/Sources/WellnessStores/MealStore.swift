import Foundation
import Observation
import SwiftUI
import os
import WellnessModels
import WellnessPersistence
import WellnessDomain
import WellnessServices

/// Where a scanned barcode was found (Q3).
public enum BarcodeLookupResult: Equatable, Sendable {
    /// One of the user's own foods (saved with this barcode): add it straight away.
    case foundLocally(FoodItem)
    /// Found online: an unsaved per-100 g food, barcode attached, for the user to
    /// review in the editor before it is saved (decision A).
    case foundOnline(FoodItem)
    /// Nobody knows it: the editor opens with only the barcode filled.
    case notFound(barcode: String)
    /// Not saved here and the online lookup got no answer.
    case offline(barcode: String)

    public var barcode: String {
        switch self {
        case .foundLocally(let food), .foundOnline(let food): food.barcode ?? ""
        case .notFound(let code), .offline(let code): code
        }
    }
}

/// One `addItems` step, for its single undo.
public struct MealItemsAdded: Equatable, Sendable, Identifiable {
    public let id = UUID()
    public let mealId: String
    public let itemIds: [String]
    public var count: Int { itemIds.count }

    public init(mealId: String, itemIds: [String]) {
        self.mealId = mealId
        self.itemIds = itemIds
    }

    public static func == (a: Self, b: Self) -> Bool { a.mealId == b.mealId && a.itemIds == b.itemIds }
}

public enum MealItemsError: Error, Equatable {
    case mealNotFound
}

/// Where a food is used, shown before the user deletes their own food.
public struct FoodUse: Equatable, Sendable {
    /// Logged meal items with this food (they keep their values and name).
    public let loggedItems: Int
    /// Meal templates and recipes with this food as an ingredient.
    public let templates: Int

    public init(loggedItems: Int, templates: Int) {
        self.loggedItems = loggedItems
        self.templates = templates
    }

    /// A template or recipe would lose an ingredient (and a recipe its numbers),
    /// so the food is taken out of them first.
    public var canDelete: Bool { templates == 0 }
}

public enum FoodDeleteError: Error, Equatable {
    /// A catalog food: never deleted.
    case catalogFood
    /// Still an ingredient of this many templates or recipes.
    case usedInTemplates(Int)
    case notFound
}

/// One deleted food, for its undo.
public struct FoodDeletion: Equatable, Sendable {
    public let food: FoodItem
    /// Logged items that were given the food's name.
    public let namedItemIds: [String]
}

@MainActor @Observable
public final class MealFeatureStore {
    public private(set) var todayMeals: [Meal] = []
    /// The day being viewed. Tracks the live "today" until the user picks another
    /// day, so an app left suspended overnight doesn't keep filing meals under
    /// yesterday (DATA-6).
    public var selectedDate: Int { explicitDate ?? Self.dateInt(from: now()) }
    /// Meals of the 7 days ending on `selectedDate`; filled by `loadWeek()`.
    public private(set) var weekMeals: [Meal] = []
    public private(set) var isLoading = false
    /// True after a failed load/save; screens show a localized alert and reset it
    /// (ARC-7). The technical detail goes to os.Logger.
    public var didFail = false
    public private(set) var foods: [FoodItem] = [] {
        didSet { foodsIndex = FoodSearchIndex(foods: foods); foodsById = Self.byId(foods) }
    }
    /// Prebuilt name index over `foods` (~4,400 with the Tzameret catalog): searching
    /// on every keystroke must not re-normalise every name (L5).
    @ObservationIgnored public private(set) var foodsIndex = FoodSearchIndex(foods: [])
    /// The user's logging habits (decayed frequency + recency), refreshed by
    /// `recentFoods()` when the picker opens; ranks `searchFoods` personally.
    public private(set) var foodUsage = FoodUsage.none
    /// Foods by id (lookups and recipe nutrition), rebuilt with `foods`.
    @ObservationIgnored public private(set) var foodsById: [String: FoodItem] = [:]
    /// Meal templates the user picks from; recipe rows (`origin == .recipe`) are
    /// kept apart in `recipes`.
    public private(set) var mealTemplates: [MealTemplate] = []
    /// The user's recipes (L11), by name.
    public private(set) var recipes: [Recipe] = []
    private var recipeTemplates: [MealTemplate] = []

    private let store: any MealStore
    private let foodStore: any FoodStore
    private let templateStore: any MealTemplateStore
    /// Online barcode lookup (Open Food Facts in the app); nil = never online.
    private let onlineLookup: (any OnlineProductLookup)?
    /// "Search more products online" in the food picker (L10); nil = not offered.
    /// One instance, so its in-memory cache of recent queries outlives the sheet.
    public let onlineSearch: OnlineFoodSearch?
    private let now: @Sendable () -> Date
    private var explicitDate: Int?
    private static let log = Logger(subsystem: "com.matan.wellnessx", category: "meals")

    /// Where a meal logged from a template is linked to it, for the favourite-meals
    /// widget's "most logged" (§25); nil = not recorded (tests, previews).
    public var templateLinks: MealTemplateLinks?

    public init(
        store: any MealStore,
        foodStore: any FoodStore,
        templateStore: any MealTemplateStore,
        onlineLookup: (any OnlineProductLookup)? = nil,
        onlineSearch: OnlineFoodSearch? = nil,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.store = store
        self.foodStore = foodStore
        self.templateStore = templateStore
        self.onlineLookup = onlineLookup
        self.onlineSearch = onlineSearch
        self.now = now
        // Online results the user already has (own or catalog food) are not offered again.
        onlineSearch?.isKnown = { [weak self] product in
            self?.foodsIndex.knows(name: product.name, brand: product.brand, barcode: product.barcode) ?? false
        }
    }

    /// Runs a throwing action; a failure is logged and raises `didFail` instead of
    /// being swallowed by `try?` (ARC-7).
    public func attempt(_ what: String = "action", _ op: () async throws -> Void) async {
        do { try await op() } catch { report(error, what) }
    }

    private func report(_ error: Error, _ what: String) {
        Self.log.error("\(what, privacy: .public) failed: \(String(describing: error), privacy: .public)")
        didFail = true
    }

    public func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            todayMeals = try await store.meals(byDate: selectedDate)
        } catch {
            report(error, "load meals")
        }
    }

    public func selectDate(_ date: Int) async {
        explicitDate = date == Self.dateInt(from: now()) ? nil : date
        await load()
        await loadWeek()
    }

    /// The 7 days ending on the selected day (GAP-6 week mode).
    public func loadWeek() async {
        let cal = Calendar.wellnessGregorian
        let end = cal.date(byAdding: .day, value: 1, to: Self.date(from: selectedDate)) ?? .now
        let start = cal.date(byAdding: .day, value: -7, to: end) ?? end
        weekMeals = await mealsInRange(start: start, end: end)
    }

    /// Kcal per day over the week window (days with no meals count as 0).
    public var weekAverageKcal: Double {
        weekMeals.reduce(0) { $0 + $1.totalKcal } / 7
    }
    public var weekTotalKcal: Double { weekMeals.reduce(0) { $0 + $1.totalKcal } }
    public var weekTotalProtein: Double { weekMeals.reduce(0) { $0 + $1.totalProtein } }
    public var weekTotalCarbs: Double { weekMeals.reduce(0) { $0 + $1.totalCarbs } }
    public var weekTotalFat: Double { weekMeals.reduce(0) { $0 + $1.totalFat } }

    public static func dateInt(from date: Date) -> Int {
        let cal = Calendar.wellnessGregorian
        return cal.component(.year, from: date) * 10000
            + cal.component(.month, from: date) * 100
            + cal.component(.day, from: date)
    }

    public static func date(from dateInt: Int) -> Date {
        var comps = DateComponents()
        comps.year = dateInt / 10000
        comps.month = (dateInt / 100) % 100
        comps.day = dateInt % 100
        return Calendar.wellnessGregorian.date(from: comps) ?? .now
    }

    // MARK: - Meals CRUD

    public func addMeal(_ meal: Meal) async throws {
        try await store.insertMeal(meal)
        await load()
    }

    public func updateMeal(_ meal: Meal) async throws {
        try await store.updateMeal(meal)
        let existing = try await store.mealItems(byMealId: meal.id)
        let existingIds = Set(existing.map(\.id))
        let newIds = Set(meal.items.map(\.id))
        for old in existing where !newIds.contains(old.id) {
            try await store.deleteMealItem(id: old.id)
        }
        for item in meal.items {
            if existingIds.contains(item.id) {
                try await store.updateMealItem(item)
            } else {
                try await store.insertMealItem(item)
            }
        }
        await load()
    }

    public func deleteMeal(id: String) async throws {
        let snapshot = todayMeals
        withAnimation { todayMeals.removeAll { $0.id == id } }
        do {
            try await store.deleteMeal(id: id)
        } catch {
            todayMeals = snapshot   // the row is still stored; put it back (DATA-11)
            report(error, "delete meal")
            throw error
        }
    }

    public func meal(byId id: String) async -> Meal? {
        do {
            return try await store.meal(byId: id)
        } catch {
            report(error, "load meal")
            return nil
        }
    }

    public func addMealItem(_ item: MealItem) async throws {
        try await store.insertMealItem(item)
        await load()
    }

    /// Several items added to one meal in one step (quick multi-add from search).
    /// Every item is saved or none is: a failure part-way removes the ones already
    /// saved and rethrows. Returns what `undoAdd` needs to take them all back.
    @discardableResult
    public func addItems(_ items: [MealItem], toMealId mealId: String) async throws -> MealItemsAdded {
        guard !items.isEmpty else { return MealItemsAdded(mealId: mealId, itemIds: []) }
        guard var meal = try await store.meal(byId: mealId) else { throw MealItemsError.mealNotFound }
        var saved: [String] = []
        do {
            for var item in items {
                item.mealId = mealId
                try await store.insertMealItem(item)
                saved.append(item.id)
            }
            meal.updatedAt = now()
            try await store.updateMeal(meal)
        } catch {
            for id in saved { try? await store.deleteMealItem(id: id) }
            await load()
            throw error
        }
        await load()
        return MealItemsAdded(mealId: mealId, itemIds: saved)
    }

    /// Takes back one `addItems` step: exactly those items, whatever else the meal
    /// holds (items added or edited since stay). Running it twice changes nothing.
    public func undoAdd(_ added: MealItemsAdded) async throws {
        guard !added.itemIds.isEmpty, var meal = try await store.meal(byId: added.mealId) else { return }
        let present = Set(meal.items.map(\.id))
        let toRemove = added.itemIds.filter(present.contains)
        guard !toRemove.isEmpty else { return }
        for id in toRemove { try await store.deleteMealItem(id: id) }
        meal.items.removeAll { toRemove.contains($0.id) }
        meal.updatedAt = now()
        try await store.updateMeal(meal)
        await load()
    }

    public func updateMealItem(_ item: MealItem) async throws {
        try await store.updateMealItem(item)
        await load()
    }

    public func deleteMealItem(id: String) async throws {
        try await store.deleteMealItem(id: id)
        await load()
    }

    // MARK: - Foods

    public func loadFoods() async {
        do {
            foods = try await foodStore.allFoods()
            if !recipeTemplates.isEmpty { rebuildRecipes() }
        } catch {
            report(error, "load foods")
        }
    }

    public func insertFood(_ food: FoodItem) async throws {
        try await foodStore.insertFood(food)
        await loadFoods()
    }

    public func updateFood(_ food: FoodItem) async throws {
        try await foodStore.updateFood(food)
        await loadFoods()
    }

    public func deleteFood(id: String) async throws {
        try await foodStore.deleteFood(id: id)
        await loadFoods()
    }

    /// Where the food `id` is used: logged meal items, and templates or recipes.
    public func use(ofFood id: String) async throws -> FoodUse {
        let logged = try await store.allMeals().reduce(0) { $0 + $1.items.filter { $0.foodId == id }.count }
        let templates = try await templateStore.allMealTemplates().filter { $0.items.contains { $0.foodId == id } }
        return FoodUse(loggedItems: logged, templates: templates.count)
    }

    /// Deletes the user's own food without changing anything already logged: meal
    /// items keep their calories and macros (they are stored on the item) and are
    /// given the food's name, so a past meal still says what was eaten. A catalog
    /// food, or one a template or recipe still uses, is not deleted.
    @discardableResult
    public func deleteCustomFood(id: String) async throws -> FoodDeletion {
        guard let food = try await foodStore.food(byId: id) else { throw FoodDeleteError.notFound }
        guard !food.isStarter else { throw FoodDeleteError.catalogFood }
        let templates = try await templateStore.allMealTemplates().filter { $0.items.contains { $0.foodId == id } }
        guard templates.isEmpty else { throw FoodDeleteError.usedInTemplates(templates.count) }
        var named: [String] = []
        for meal in try await store.allMeals() {
            for var item in meal.items where item.foodId == id && item.quickName == nil {
                item.quickName = food.name
                try await store.updateMealItem(item)
                named.append(item.id)
            }
        }
        try await foodStore.deleteFood(id: id)
        await loadFoods()
        await load()
        return FoodDeletion(food: food, namedItemIds: named)
    }

    /// Brings a deleted food back (its logged items never changed).
    public func undoDeleteFood(_ deletion: FoodDeletion) async throws {
        try await foodStore.insertFood(deletion.food)
        await loadFoods()
        await load()
    }

    /// Saved foods that look like the one being created (same name, or one typo away).
    public func similarFoods(toName name: String, brand: String?, excluding id: String? = nil) -> [FoodItem] {
        FoodDuplicates.similar(toName: name, brand: brand, in: foods, excluding: id)
    }

    public func food(byId id: String) -> FoodItem? {
        foodsById[id]
    }

    /// Foods matching `query`, best match first, foods the user logs most first among
    /// equal matches; when empty, logged foods first, then every food (own foods first).
    public func searchFoods(_ query: String) -> [FoodItem] {
        foodsIndex.search(query, usage: foodUsage)
    }

    private static func byId(_ foods: [FoodItem]) -> [String: FoodItem] {
        Dictionary(foods.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    // MARK: - Barcode lookup (Q3)

    /// Looks a scanned barcode up: the user's own foods first (instant, offline),
    /// then online. Only the barcode number is sent online.
    public func lookUpBarcode(_ raw: String) async -> BarcodeLookupResult {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let code = Barcode.normalized(trimmed) else { return .notFound(barcode: trimmed) }
        do {
            if let own = try await foodStore.food(byBarcode: code) { return .foundLocally(own) }
        } catch {
            report(error, "barcode lookup")   // still worth asking online
        }
        guard let onlineLookup else { return .notFound(barcode: code) }
        switch await onlineLookup.product(barcode: code) {
        case .found(let product): return .foundOnline(product.food(id: UUID().uuidString, now: now()))
        case .notFound: return .notFound(barcode: code)
        case .offline: return .offline(barcode: code)
        }
    }

    /// A product picked from the online name search (L10): if one of the user's
    /// foods already has its barcode, that food (no duplicate); otherwise an unsaved
    /// per-100 g food for the editor, barcode attached when the product has one.
    public func foodForOnlineProduct(_ product: OnlineFoodProduct) async -> BarcodeLookupResult {
        if let code = Barcode.normalized(product.barcode) {
            do {
                if let own = try await foodStore.food(byBarcode: code) { return .foundLocally(own) }
            } catch {
                report(error, "online pick lookup")
            }
        }
        return .foundOnline(product.food(id: UUID().uuidString, now: now()))
    }

    // MARK: - Meal Templates

    public func loadTemplates() async {
        do {
            let all = try await templateStore.allMealTemplates()
            mealTemplates = all.filter { $0.origin != .recipe }
            recipeTemplates = all.filter { $0.origin == .recipe }
            rebuildRecipes()
        } catch {
            report(error, "load templates")
        }
    }

    private func rebuildRecipes() {
        recipes = recipeTemplates
            .compactMap { RecipeCodec.recipe(from: $0, food: food(byId: $0.id)) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    // MARK: - Recipes (L11)

    public func recipe(byId id: String) -> Recipe? {
        recipes.first { $0.id == id }
    }

    /// Saves a recipe: its food (the nutrition snapshot it is logged by) and its
    /// ingredient rows. Meals already logged keep their own numbers.
    public func saveRecipe(_ recipe: Recipe) async throws {
        var recipe = recipe
        recipe.servings = FoodNutritionMath.validServings(recipe.servings)
        recipe.cookedGrams = FoodNutritionMath.validCookedGrams(recipe.cookedGrams)
        recipe.updatedAt = now()
        let food = FoodNutritionMath.recipeFood(recipe, foods: foodsById)
        let template = RecipeCodec.template(for: recipe)
        let previous = self.recipe(byId: recipe.id)
        let exists = recipeTemplates.contains { $0.id == recipe.id }
        if exists {
            if self.food(byId: recipe.id) != nil {
                try await foodStore.updateFood(food)
            } else {
                try await foodStore.insertFood(food)
            }
            try await updateMealTemplate(template)
            if let previous { try await restateLoggedAmounts(from: previous, to: recipe) }
        } else {
            try await foodStore.insertFood(food)
            try await insertMealTemplate(template)
        }
        await loadFoods()
        rebuildRecipes()
    }

    /// After a recipe switched between per serving and per 100 g, logged items of it
    /// keep meaning the same portion (their calories never change).
    private func restateLoggedAmounts(from old: Recipe, to new: Recipe) async throws {
        guard FoodNutritionMath.recipeAmountAfterUnitChange(1, from: old, to: new) != nil else { return }
        var changed = false
        for meal in try await store.allMeals() {
            for var item in meal.items where item.foodId == new.id {
                guard let amount = FoodNutritionMath.recipeAmountAfterUnitChange(item.amount, from: old, to: new)
                else { continue }
                item.amount = amount
                try await store.updateMealItem(item)
                changed = true
            }
        }
        if changed { await load() }
    }

    /// Deletes a recipe and its food. Logged meal items keep their numbers.
    public func deleteRecipe(id: String) async throws {
        withAnimation { recipes.removeAll { $0.id == id } }
        recipeTemplates.removeAll { $0.id == id }
        try await templateStore.deleteMealTemplate(id: id)
        if food(byId: id) != nil {
            try await foodStore.deleteFood(id: id)
        }
        await loadFoods()
    }

    /// Saves a copy of `recipe` named `name`; returns it.
    @discardableResult
    public func duplicateRecipe(_ recipe: Recipe, name: String) async throws -> Recipe {
        let copy = RecipeCodec.duplicate(recipe, name: name, id: Recipe.makeId(), now: now())
        try await saveRecipe(copy)
        return copy
    }

    public func insertMealTemplate(_ template: MealTemplate) async throws {
        try await templateStore.insertMealTemplate(template)
        for item in template.items {
            try await templateStore.insertMealTemplateItem(item)
        }
        await loadTemplates()
    }

    public func updateMealTemplate(_ template: MealTemplate) async throws {
        try await templateStore.updateMealTemplate(template)
        // Header edits don't touch items; diff them like `updateMeal` does (DATA-1).
        let existing = try await templateStore.mealTemplateItems(byTemplateId: template.id)
        let existingIds = Set(existing.map(\.id))
        let newIds = Set(template.items.map(\.id))
        for old in existing where !newIds.contains(old.id) {
            try await templateStore.deleteMealTemplateItem(id: old.id)
        }
        for item in template.items {
            if existingIds.contains(item.id) {
                try await templateStore.updateMealTemplateItem(item)
            } else {
                try await templateStore.insertMealTemplateItem(item)
            }
        }
        await loadTemplates()
    }

    public func deleteMealTemplate(id: String) async throws {
        withAnimation { mealTemplates.removeAll { $0.id == id } }
        try await templateStore.deleteMealTemplate(id: id)
    }

    /// `sourceEventId` links the log to the planned event it fulfils (DATA-7).
    /// Logs a template (a favourite) as a meal now, with today's foods loaded
    /// so its numbers are current; returns the saved meal (its undo is deleting it).
    @discardableResult
    public func logTemplate(_ template: MealTemplate) async throws -> Meal {
        await loadFoods()
        let meal = mealFromTemplate(template)
        try await addMeal(meal)
        return meal
    }

    public func mealFromTemplate(_ template: MealTemplate, sourceEventId: String? = nil) -> Meal {
        let mealId = UUID().uuidString
        let items = template.items.compactMap { tItem -> MealItem? in
            guard let food = food(byId: tItem.foodId) else { return nil }
            let macros = FoodNutritionMath.computeMacros(food, storedQuantity: tItem.amount)
            return MealItem(
                id: UUID().uuidString, mealId: mealId, foodId: tItem.foodId,
                amount: tItem.amount, kcal: macros.kcal, protein: macros.protein,
                carbs: macros.carbs, fat: macros.fat
            )
        }
        templateLinks?.record(mealId: mealId, templateId: template.id,
                              day: selectedDate, today: Self.dateInt(from: now()))
        return Meal(
            id: mealId, date: selectedDate, name: template.name,
            loggedAt: now(), sourceEventId: sourceEventId, items: items
        )
    }

    public func toggleFavorite(id: String) async throws {
        guard let idx = mealTemplates.firstIndex(where: { $0.id == id }) else { return }
        let newValue = !mealTemplates[idx].isFavorite
        withAnimation { mealTemplates[idx].isFavorite = newValue }
        do {
            try await templateStore.setMealTemplateFavorite(id: id, isFavorite: newValue)
        } catch {
            withAnimation { mealTemplates[idx].isFavorite = !newValue }
            report(error, "toggle favorite")
            throw error
        }
    }

    /// A fresh copy of `meal` dated today: new ids, logged now, not linked to any
    /// planned event (the copy fulfils nothing on the calendar).
    public func copyForToday(_ meal: Meal) -> Meal {
        copy(meal, to: Self.dateInt(from: now()))
    }

    /// A fresh copy of `meal` filed under `date` (F2): new meal and item ids (editing
    /// the copy never edits the original), quick-add items included, no planned-event
    /// link. Copied to today it is logged now; to another day it keeps the original's
    /// time of day on that day, so the day's history stays in eating order.
    public func copy(_ meal: Meal, to date: Int) -> Meal {
        let id = UUID().uuidString
        let at = now()
        let loggedAt: Date
        if date == Self.dateInt(from: at) {
            loggedAt = at
        } else {
            let cal = Calendar.wellnessGregorian
            let source = meal.loggedAt ?? meal.createdAt
            let time = cal.dateComponents([.hour, .minute, .second], from: source)
            loggedAt = cal.date(
                bySettingHour: time.hour ?? 12, minute: time.minute ?? 0, second: time.second ?? 0,
                of: Self.date(from: date)) ?? Self.date(from: date)
        }
        return Meal(
            id: id, date: date, name: meal.name, note: meal.note,
            createdAt: at, updatedAt: at, loggedAt: loggedAt, sourceEventId: nil,
            items: meal.items.map { Self.copiedItem($0, into: id) })
    }

    /// An item copied into another meal: a new id (editing the copy never edits the
    /// original), the same food, amount and numbers, a quick add's name kept.
    public static func copiedItem(_ item: MealItem, into mealId: String) -> MealItem {
        MealItem(id: UUID().uuidString, mealId: mealId, foodId: item.foodId, amount: item.amount,
                 kcal: item.kcal, protein: item.protein, carbs: item.carbs, fat: item.fat,
                 quickName: item.quickName)
    }

    // MARK: - Repeat a past meal

    /// Now, by the store's (injected) clock.
    public var currentDate: Date { now() }

    /// The slot a new meal gets now (its default name).
    public var newMealSlot: MealTimeSlot { MealLoggingDefaults.slot(at: now()) }

    /// Today as a date int, by the store's (injected) clock.
    public var today: Int { Self.dateInt(from: now()) }

    /// Days the "repeat a past meal" list looks back, today included.
    public static let pastMealDays = 7

    /// The meals logged in the last `days` days (today included) that have items,
    /// grouped by time-of-day slot, the slot of `targetMealId` first; the target
    /// itself is left out (repeating a meal into itself would only double it).
    public func pastMeals(days: Int = MealFeatureStore.pastMealDays, for targetMealId: String?) async -> [PastMeals.Group] {
        let cal = Calendar.wellnessGregorian
        let today = cal.startOfDay(for: now())
        let end = cal.date(byAdding: .day, value: 1, to: today) ?? now()
        let start = cal.date(byAdding: .day, value: -(days - 1), to: today) ?? today
        let meals = await mealsInRange(start: start, end: end)
        let target = targetMealId.flatMap { id in meals.first { $0.id == id } }
        // The meal being filled sets the slot shown first; a new meal (not saved yet,
        // or on another day) goes by the hour now, like the editor's default name.
        let preferred = target.map { MealTimeSlot.of($0) } ?? MealTimeSlot(hour: cal.component(.hour, from: now()))
        return PastMeals.grouped(meals, preferred: preferred, excluding: targetMealId)
    }

    /// Copies every item of `source` into the meal `targetMealId` as one step (the
    /// same copy rules as F2's copy-a-meal), with one undo (`undoAdd`).
    @discardableResult
    public func repeatMeal(_ source: Meal, into targetMealId: String) async throws -> MealItemsAdded {
        try await addItems(source.items.map { Self.copiedItem($0, into: targetMealId) }, toMealId: targetMealId)
    }

    /// Saves a copy of `meal` under `date` and returns it.
    @discardableResult
    public func copyMeal(_ meal: Meal, to date: Int) async throws -> Meal {
        let copied = copy(meal, to: date)
        try await store.insertMeal(copied)
        await load()
        return copied
    }

    /// The meals of `date` a day copy would take: every logged meal with at least
    /// one item. Planned meals are calendar events, never `Meal` rows, so a day
    /// copy can't pick up something that was only planned (F2 risk).
    public func copyableMeals(on date: Int) async throws -> [Meal] {
        try await store.meals(byDate: date).filter { !$0.items.isEmpty }
    }

    /// The day before `date`, as a date int.
    public static func dayBefore(_ date: Int) -> Int {
        let previous = Calendar.wellnessGregorian.date(byAdding: .day, value: -1, to: Self.date(from: date))
        return dateInt(from: previous ?? Self.date(from: date))
    }

    /// How many meals of the day before the selected one a "copy yesterday" would
    /// take (0 on a failed read: the shortcut simply doesn't show).
    public func previousDayCopyableCount() async -> Int {
        (try? await copyableMeals(on: Self.dayBefore(selectedDate)).count) ?? 0
    }

    /// Copies every logged meal of `source` to `target` (F2). Returns how many meals
    /// were copied; copying a day onto itself copies nothing.
    @discardableResult
    public func copyDay(from source: Int, to target: Int) async throws -> Int {
        guard source != target else { return 0 }
        let meals = try await copyableMeals(on: source)
        for meal in meals {
            try await store.insertMeal(copy(meal, to: target))
        }
        await load()
        return meals.count
    }

    /// The user's recent and most-logged foods (`FoodUsage`: every log counts, halving
    /// every two weeks, over the last 90 days), for the food picker. Also refreshes
    /// `foodUsage`, which personalises `searchFoods`.
    public func recentFoods(limit: Int = 8) async -> [RecentFood] {
        let cal = Calendar.wellnessGregorian
        let end = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now())) ?? now()
        let start = cal.date(byAdding: .day, value: -FoodUsage.windowDays, to: end) ?? end
        let known = Set(foods.map(\.id))
        let meals = await mealsInRange(start: start, end: end)
        let usage = FoodUsage.from(meals, now: now())
        foodUsage = FoodUsage(scores: usage.scores.filter { known.contains($0.key) },
                              lastAmounts: usage.lastAmounts)
        let counts = Dictionary(RecentFoods.rank(meals, limit: .max).map { ($0.foodId, $0.count) },
                                uniquingKeysWith: { a, _ in a })
        return foodUsage.top(limit).map { r in
            var r = r
            r.count = counts[r.foodId] ?? 0
            return r
        }
    }

    public var favoriteMealTemplates: [MealTemplate] {
        mealTemplates.filter(\.isFavorite)
    }

    // MARK: - Range queries

    public func mealsInRange(start: Date, end: Date) async -> [Meal] {
        do {
            return try await store.mealsInRange(start: start, end: end)
        } catch {
            report(error, "load meal range")
            return []
        }
    }

    // MARK: - Computed

    public var totalKcal: Double { todayMeals.reduce(0) { $0 + $1.totalKcal } }
    public var totalProtein: Double { todayMeals.reduce(0) { $0 + $1.totalProtein } }
    public var totalCarbs: Double { todayMeals.reduce(0) { $0 + $1.totalCarbs } }
    public var totalFat: Double { todayMeals.reduce(0) { $0 + $1.totalFat } }
}
