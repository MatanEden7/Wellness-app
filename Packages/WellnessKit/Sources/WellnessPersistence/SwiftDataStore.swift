import Foundation
import SwiftData
import WellnessModels

@ModelActor
public actor SwiftDataStore {
    /// Live rows only. Tombstoned rows are retained so deletions can propagate,
    /// but they must never surface to a caller — a single missed filter makes
    /// deleted meals reappear, so every read goes through here.
    private func fetchLive<T: PersistentModel>(_ type: T.Type) throws -> [T] {
        try live(modelContext.fetch(FetchDescriptor<T>()))
    }

    private func fetchLive<T: PersistentModel>(_ descriptor: FetchDescriptor<T>) throws -> [T] {
        try live(modelContext.fetch(descriptor))
    }

    private func live<T: PersistentModel>(_ rows: [T]) -> [T] {
        rows.filter { ($0 as? any SyncTracked)?.syncDeletedAt == nil }
    }

    private func find<T: PersistentModel & UIDKeyed>(_ type: T.Type, uid: String) throws -> T? {
        try findIncludingTombstoned(type, uid: uid).flatMap {
            ($0 as? any SyncTracked)?.syncDeletedAt == nil ? $0 : nil
        }
    }

    /// Includes tombstones. Only for insert, which must revive a tombstoned row
    /// rather than create a duplicate — ids are kept unique here (CloudKit forbids a
    /// `.unique` constraint; `deduplicate()` cleans up what sync brings in), and
    /// re-inserting a deleted id is exactly what backup restore does (D32).
    private func findIncludingTombstoned<T: PersistentModel & UIDKeyed>(
        _ type: T.Type, uid target: String
    ) throws -> T? {
        // Predicate + fetchLimit 1 rather than scanning the whole table: backup
        // import upserts every row, which made this O(N^2) (BAK-6).
        // Built from the model's own concrete key path: `#Predicate<T> { $0.uid == … }`
        // goes through the protocol requirement, and in an optimised (Release) build
        // SwiftData can't map that key path to a stored property and traps
        // ("Couldn't find \SDFoodItem.<computed …>") — BR-3.
        let keyPath = T.uidKeyPath
        let predicate = Predicate<T> { row in
            PredicateExpressions.build_Equal(
                lhs: PredicateExpressions.build_KeyPath(root: row, keyPath: keyPath),
                rhs: PredicateExpressions.build_Arg(target)
            )
        }
        var d = FetchDescriptor<T>(predicate: predicate)
        d.fetchLimit = 1
        return try modelContext.fetch(d).first
    }

    /// Insert, or revive-and-overwrite if the id exists as a tombstone.
    private func upsert<T: PersistentModel & SyncTracked & UIDKeyed>(
        _ uid: String, _ make: () -> T, _ apply: (T) -> Void
    ) throws {
        if let existing = try findIncludingTombstoned(T.self, uid: uid) {
            apply(existing)
            existing.markRestored()
        } else {
            let row = make()
            row.markUpdated()
            modelContext.insert(row)
        }
    }

    /// Drops tombstones older than the sync horizon so the store doesn't grow
    /// forever. Safe to call at any time: a tombstone older than the horizon can
    /// no longer be needed by any device that syncs at all.
    public func purgeTombstones(olderThan horizon: Date) throws {
        func purge<T: PersistentModel>(_ type: T.Type) throws {
            for row in try modelContext.fetch(FetchDescriptor<T>()) {
                if let t = (row as? any SyncTracked)?.syncDeletedAt, t < horizon {
                    modelContext.delete(row)
                }
            }
        }
        try purge(SDMealItem.self);          try purge(SDMeal.self)
        try purge(SDMealTemplateItem.self);  try purge(SDMealTemplate.self)
        try purge(SDSetEntry.self);          try purge(SDWorkoutSession.self)
        try purge(SDTemplateExercise.self);  try purge(SDWorkoutTemplate.self)
        try purge(SDFoodItem.self);          try purge(SDExercise.self)
        try purge(SDSleepEntry.self);        try purge(SDBodyWeightEntry.self)
        try purge(SDScheduledEvent.self);    try purge(SDUserProfile.self)
        try purge(SDEventOccurrence.self);   try purge(SDWaterDay.self)
        try purge(SDFastingSession.self);    try purge(SDBodyMeasurement.self)
        try modelContext.save()
    }
}

// MARK: - Duplicate cleanup (iCloud readiness)

extension SwiftDataStore {
    /// Merges rows that share an id, keeping the most recently written one.
    ///
    /// Without a `.unique` constraint (CloudKit forbids it) two devices that each
    /// create or restore the same id end up with two rows once iCloud syncs. Run
    /// after a sync import; on a device-only store it finds nothing. Returns how
    /// many rows it removed.
    @discardableResult
    public func deduplicate() throws -> Int {
        var removed = 0
        removed += try dedupe(SDFoodItem.self)
        removed += try dedupe(SDMeal.self)
        removed += try dedupe(SDMealItem.self)
        removed += try dedupe(SDMealTemplate.self)
        removed += try dedupe(SDMealTemplateItem.self)
        removed += try dedupe(SDExercise.self)
        removed += try dedupe(SDWorkoutTemplate.self)
        removed += try dedupe(SDTemplateExercise.self)
        removed += try dedupe(SDWorkoutSession.self)
        removed += try dedupe(SDSetEntry.self)
        removed += try dedupe(SDSleepEntry.self)
        removed += try dedupe(SDBodyWeightEntry.self)
        removed += try dedupe(SDScheduledEvent.self)
        removed += try dedupe(SDEventOccurrence.self)
        removed += try dedupe(SDWaterDay.self)
        removed += try dedupe(SDFastingSession.self)
        removed += try dedupe(SDBodyMeasurement.self)
        // One profile row: keep the newest under the fixed key.
        let profiles = try modelContext.fetch(FetchDescriptor<SDUserProfile>())
            .sorted { $0.syncUpdatedAt > $1.syncUpdatedAt }
        for extra in profiles.dropFirst() { modelContext.delete(extra); removed += 1 }
        if removed > 0 { try modelContext.save() }
        return removed
    }

    private func dedupe<T: PersistentModel & SyncTracked & UIDKeyed>(_ type: T.Type) throws -> Int {
        let rows = try modelContext.fetch(FetchDescriptor<T>())
        var removed = 0
        for (_, copies) in Dictionary(grouping: rows, by: \.uid) where copies.count > 1 {
            // Newest write wins; a tombstone written last wins too (the delete is newest).
            let ordered = copies.sorted { $0.syncUpdatedAt > $1.syncUpdatedAt }
            for extra in ordered.dropFirst() { modelContext.delete(extra); removed += 1 }
        }
        return removed
    }
}

protocol UIDKeyed {
    var uid: String { get }
    /// The stored `uid` property as a concrete key path, for predicates built in
    /// generic code (see `findIncludingTombstoned`).
    static var uidKeyPath: KeyPath<Self, String> & Sendable { get }
}
extension SDFoodItem: UIDKeyed { static var uidKeyPath: KeyPath<SDFoodItem, String> & Sendable { \SDFoodItem.uid } }
extension SDMeal: UIDKeyed { static var uidKeyPath: KeyPath<SDMeal, String> & Sendable { \SDMeal.uid } }
extension SDMealItem: UIDKeyed { static var uidKeyPath: KeyPath<SDMealItem, String> & Sendable { \SDMealItem.uid } }
extension SDMealTemplate: UIDKeyed { static var uidKeyPath: KeyPath<SDMealTemplate, String> & Sendable { \SDMealTemplate.uid } }
extension SDMealTemplateItem: UIDKeyed { static var uidKeyPath: KeyPath<SDMealTemplateItem, String> & Sendable { \SDMealTemplateItem.uid } }
extension SDExercise: UIDKeyed { static var uidKeyPath: KeyPath<SDExercise, String> & Sendable { \SDExercise.uid } }
extension SDWorkoutTemplate: UIDKeyed { static var uidKeyPath: KeyPath<SDWorkoutTemplate, String> & Sendable { \SDWorkoutTemplate.uid } }
extension SDTemplateExercise: UIDKeyed { static var uidKeyPath: KeyPath<SDTemplateExercise, String> & Sendable { \SDTemplateExercise.uid } }
extension SDWorkoutSession: UIDKeyed { static var uidKeyPath: KeyPath<SDWorkoutSession, String> & Sendable { \SDWorkoutSession.uid } }
extension SDSetEntry: UIDKeyed { static var uidKeyPath: KeyPath<SDSetEntry, String> & Sendable { \SDSetEntry.uid } }
extension SDSleepEntry: UIDKeyed { static var uidKeyPath: KeyPath<SDSleepEntry, String> & Sendable { \SDSleepEntry.uid } }
extension SDBodyWeightEntry: UIDKeyed { static var uidKeyPath: KeyPath<SDBodyWeightEntry, String> & Sendable { \SDBodyWeightEntry.uid } }
extension SDScheduledEvent: UIDKeyed { static var uidKeyPath: KeyPath<SDScheduledEvent, String> & Sendable { \SDScheduledEvent.uid } }
extension SDEventOccurrence: UIDKeyed { static var uidKeyPath: KeyPath<SDEventOccurrence, String> & Sendable { \SDEventOccurrence.uid } }
extension SDWaterDay: UIDKeyed { static var uidKeyPath: KeyPath<SDWaterDay, String> & Sendable { \SDWaterDay.uid } }
extension SDFastingSession: UIDKeyed { static var uidKeyPath: KeyPath<SDFastingSession, String> & Sendable { \SDFastingSession.uid } }
extension SDBodyMeasurement: UIDKeyed { static var uidKeyPath: KeyPath<SDBodyMeasurement, String> & Sendable { \SDBodyMeasurement.uid } }

// MARK: - FoodStore

extension SwiftDataStore: FoodStore {
    public func allFoods() throws -> [FoodItem] {
        try fetchLive(SDFoodItem.self).map(\.asModel)
    }

    public func starterFoods() throws -> [FoodItem] {
        let pred = #Predicate<SDFoodItem> { $0.isStarter }
        return try fetchLive(FetchDescriptor(predicate: pred)).map(\.asModel)
    }

    public func userFoods() throws -> [FoodItem] {
        let pred = #Predicate<SDFoodItem> { !$0.isStarter }
        return try fetchLive(FetchDescriptor(predicate: pred)).map(\.asModel)
    }

    public func food(byId id: String) throws -> FoodItem? {
        try find(SDFoodItem.self, uid: id)?.asModel
    }

    public func food(byBarcode barcode: String) throws -> FoodItem? {
        let code: String? = barcode.trimmingCharacters(in: .whitespaces)
        guard code?.isEmpty == false else { return nil }
        let pred = #Predicate<SDFoodItem> { $0.barcode == code }
        return try fetchLive(FetchDescriptor(predicate: pred))
            .max { $0.updatedAt < $1.updatedAt }?.asModel
    }

    public func insertFood(_ food: FoodItem) throws {
        try upsert(food.id, { SDFoodItem(food) }, { $0.apply(food) })
        try modelContext.save()
    }

    /// One fetch of the table and one save for the whole batch: inserting the
    /// ~4,000 Tzameret foods one `insertFood` at a time (a fetch and a save each)
    /// took seconds at setup.
    public func insertFoods(_ foods: [FoodItem]) throws {
        guard !foods.isEmpty else { return }
        var existing: [String: SDFoodItem] = [:]
        for row in try modelContext.fetch(FetchDescriptor<SDFoodItem>()) where existing[row.uid] == nil {
            existing[row.uid] = row
        }
        for food in foods {
            if let row = existing[food.id] {
                row.apply(food)
                row.markRestored()
            } else {
                let row = SDFoodItem(food)
                row.markUpdated()
                modelContext.insert(row)
                existing[food.id] = row
            }
        }
        try modelContext.save()
    }

    public func updateFoods(_ foods: [FoodItem]) throws {
        guard !foods.isEmpty else { return }
        var live: [String: SDFoodItem] = [:]
        for row in try fetchLive(SDFoodItem.self) where live[row.uid] == nil { live[row.uid] = row }
        for food in foods {
            guard let row = live[food.id] else { continue }
            row.apply(food)
            row.markUpdated()
        }
        try modelContext.save()
    }

    public func updateFood(_ food: FoodItem) throws {
        guard let sd = try find(SDFoodItem.self, uid: food.id) else { return }
        sd.apply(food)
        sd.markUpdated()
        try modelContext.save()
    }

    public func deleteFood(id: String) throws {
        guard let sd = try find(SDFoodItem.self, uid: id) else { return }
        sd.markDeleted()
        try modelContext.save()
    }
}

// MARK: - MealStore

extension SwiftDataStore: MealStore {
    public func allMeals() throws -> [Meal] {
        let meals = try fetchLive(SDMeal.self)
        return try mealsWithItems(meals)
    }

    public func meal(byId id: String) throws -> Meal? {
        guard let sd = try find(SDMeal.self, uid: id) else { return nil }
        return try mealsWithItems([sd]).first
    }

    public func meals(byDate date: Int) throws -> [Meal] {
        let pred = #Predicate<SDMeal> { $0.date == date }
        let meals = try fetchLive(FetchDescriptor(predicate: pred))
        return try mealsWithItems(meals)
    }

    public func recentMeals(limit: Int) throws -> [Meal] {
        // Tombstones are excluded in the predicate, before the limit applies —
        // filtering afterwards returned fewer than `limit` rows (DATA-5).
        var d = FetchDescriptor<SDMeal>(
            predicate: #Predicate { $0.syncDeletedAt == nil },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        d.fetchLimit = limit
        let meals = try fetchLive(d)
        return try mealsWithItems(meals)
    }

    public func insertMeal(_ meal: Meal) throws {
        try upsert(meal.id, { SDMeal(meal) }, { $0.apply(meal) })
        for item in meal.items { try upsert(item.id, { SDMealItem(item) }, { $0.apply(item) }) }
        try modelContext.save()
    }

    public func updateMeal(_ meal: Meal) throws {
        guard let sd = try find(SDMeal.self, uid: meal.id) else { return }
        sd.applyEdit(meal, now: .now)
        sd.markUpdated()
        try modelContext.save()
    }

    public func deleteMeal(id: String) throws {
        let itemPred = #Predicate<SDMealItem> { $0.mealId == id }
        for item in try fetchLive(FetchDescriptor(predicate: itemPred)) {
            item.markDeleted()
        }
        if let sd = try find(SDMeal.self, uid: id) { sd.markDeleted() }
        try modelContext.save()
    }

    public func mealItems(byMealId mealId: String) throws -> [MealItem] {
        let pred = #Predicate<SDMealItem> { $0.mealId == mealId }
        return try fetchLive(FetchDescriptor(predicate: pred)).map(\.asModel)
    }

    public func insertMealItem(_ item: MealItem) throws {
        try upsert(item.id, { SDMealItem(item) }, { $0.apply(item) })
        try modelContext.save()
    }

    public func updateMealItem(_ item: MealItem) throws {
        guard let sd = try find(SDMealItem.self, uid: item.id) else { return }
        sd.apply(item)
        sd.markUpdated()
        try modelContext.save()
    }

    public func deleteMealItem(id: String) throws {
        guard let sd = try find(SDMealItem.self, uid: id) else { return }
        sd.markDeleted()
        try modelContext.save()
    }

    /// Meals are filed by their own `date` (yyyymmdd, the day the meal belongs
    /// to), never by `createdAt`: logging yesterday's dinner today, or editing an
    /// old meal, must not move it into today's totals (DATA-4). `end` is
    /// exclusive when it falls exactly on a day boundary, otherwise its day is
    /// included.
    public func mealsInRange(start: Date, end: Date) throws -> [Meal] {
        let range = MealDayRange(start: start, end: end)
        let startInt = range.startInt, endInt = range.endInt
        let endIsBoundary = range.endIsBoundary
        let pred = #Predicate<SDMeal> {
            $0.syncDeletedAt == nil && $0.date >= startInt
                && (endIsBoundary ? $0.date < endInt : $0.date <= endInt)
        }
        let meals = try fetchLive(FetchDescriptor(predicate: pred))
        return try mealsWithItems(meals)
    }

    /// One items query for all meals, grouped in memory — not one fetch per meal
    /// (PERF-1: the Analytics Year view used to issue ~1,000 fetches).
    private func mealsWithItems(_ meals: [SDMeal]) throws -> [Meal] {
        guard !meals.isEmpty else { return [] }
        let ids = meals.map(\.uid)
        let pred = #Predicate<SDMealItem> { ids.contains($0.mealId) }
        let grouped = Dictionary(grouping: try fetchLive(FetchDescriptor(predicate: pred)).map(\.asModel),
                                 by: \.mealId)
        return meals.map { $0.asModel(items: grouped[$0.uid] ?? []) }
    }
}

// MARK: - MealTemplateStore

extension SwiftDataStore: MealTemplateStore {
    public func allMealTemplates() throws -> [MealTemplate] {
        let templates = try fetchLive(SDMealTemplate.self)
        guard !templates.isEmpty else { return [] }
        let items = try fetchLive(SDMealTemplateItem.self).map(\.asModel)
        let grouped = Dictionary(grouping: items, by: \.templateId)
        return templates.map { $0.asModel(items: grouped[$0.uid] ?? []) }
    }

    public func mealTemplate(byId id: String) throws -> MealTemplate? {
        guard let sd = try find(SDMealTemplate.self, uid: id) else { return nil }
        return try templateWithItems(sd)
    }

    public func insertMealTemplate(_ template: MealTemplate) throws {
        try upsert(template.id, { SDMealTemplate(template) }, { $0.apply(template) })
        for item in template.items { try upsert(item.id, { SDMealTemplateItem(item) }, { $0.apply(item) }) }
        try modelContext.save()
    }

    public func updateMealTemplate(_ template: MealTemplate) throws {
        guard let sd = try find(SDMealTemplate.self, uid: template.id) else { return }
        sd.applyEdit(template, now: .now)
        sd.markUpdated()
        try modelContext.save()
    }

    public func setMealTemplateFavorite(id: String, isFavorite: Bool) throws {
        guard let sd = try find(SDMealTemplate.self, uid: id) else { return }
        sd.isFavorite = isFavorite
        sd.markUpdated()
        try modelContext.save()
    }

    public func deleteMealTemplate(id: String) throws {
        let itemPred = #Predicate<SDMealTemplateItem> { $0.templateId == id }
        for item in try fetchLive(FetchDescriptor(predicate: itemPred)) {
            item.markDeleted()
        }
        if let sd = try find(SDMealTemplate.self, uid: id) { sd.markDeleted() }
        try modelContext.save()
    }

    public func mealTemplateItems(byTemplateId id: String) throws -> [MealTemplateItem] {
        let pred = #Predicate<SDMealTemplateItem> { $0.templateId == id }
        return try fetchLive(FetchDescriptor(predicate: pred)).map(\.asModel)
    }

    public func insertMealTemplateItem(_ item: MealTemplateItem) throws {
        try upsert(item.id, { SDMealTemplateItem(item) }, { $0.apply(item) })
        try modelContext.save()
    }

    public func updateMealTemplateItem(_ item: MealTemplateItem) throws {
        guard let sd = try find(SDMealTemplateItem.self, uid: item.id) else { return }
        sd.apply(item)
        sd.markUpdated()
        try modelContext.save()
    }

    public func deleteMealTemplateItem(id: String) throws {
        guard let sd = try find(SDMealTemplateItem.self, uid: id) else { return }
        sd.markDeleted()
        try modelContext.save()
    }

    private func templateWithItems(_ sd: SDMealTemplate) throws -> MealTemplate {
        let items = try mealTemplateItems(byTemplateId: sd.uid)
        return sd.asModel(items: items)
    }
}

// MARK: - ExerciseStore

extension SwiftDataStore: ExerciseStore {
    public func allExercises() throws -> [Exercise] {
        try fetchLive(SDExercise.self).map(\.asModel)
    }

    public func exercise(byId id: String) throws -> Exercise? {
        try find(SDExercise.self, uid: id)?.asModel
    }

    public func insertExercise(_ exercise: Exercise) throws {
        try upsert(exercise.id, { SDExercise(exercise) }, { $0.apply(exercise) })
        try modelContext.save()
    }

    public func updateExercise(_ exercise: Exercise) throws {
        guard let sd = try find(SDExercise.self, uid: exercise.id) else { return }
        sd.apply(exercise)
        sd.markUpdated()
        try modelContext.save()
    }

    public func deleteExercise(id: String) throws {
        guard let sd = try find(SDExercise.self, uid: id) else { return }
        sd.markDeleted()
        try modelContext.save()
    }
}

// MARK: - WorkoutTemplateStore

extension SwiftDataStore: WorkoutTemplateStore {
    public func allWorkoutTemplates() throws -> [WorkoutTemplate] {
        let templates = try fetchLive(SDWorkoutTemplate.self)
        guard !templates.isEmpty else { return [] }
        let exercises = try fetchLive(SDTemplateExercise.self).map(\.asModel)
            .sorted { $0.orderIndex < $1.orderIndex }
        let grouped = Dictionary(grouping: exercises, by: \.templateId)
        return templates.map { $0.asModel(exercises: grouped[$0.uid] ?? []) }
    }

    public func workoutTemplate(byId id: String) throws -> WorkoutTemplate? {
        guard let sd = try find(SDWorkoutTemplate.self, uid: id) else { return nil }
        return try workoutTemplateWithExercises(sd)
    }

    public func insertWorkoutTemplate(_ template: WorkoutTemplate) throws {
        try upsert(template.id, { SDWorkoutTemplate(template) }, { $0.apply(template) })
        for ex in template.exercises { try upsert(ex.id, { SDTemplateExercise(ex) }, { $0.apply(ex) }) }
        try modelContext.save()
    }

    public func updateWorkoutTemplate(_ template: WorkoutTemplate) throws {
        guard let sd = try find(SDWorkoutTemplate.self, uid: template.id) else { return }
        sd.applyEdit(template)
        sd.markUpdated()
        try modelContext.save()
    }

    public func setWorkoutTemplateFavorite(id: String, isFavorite: Bool) throws {
        guard let sd = try find(SDWorkoutTemplate.self, uid: id) else { return }
        sd.isFavorite = isFavorite
        sd.markUpdated()
        try modelContext.save()
    }

    public func deleteWorkoutTemplate(id: String) throws {
        let pred = #Predicate<SDTemplateExercise> { $0.templateId == id }
        for ex in try fetchLive(FetchDescriptor(predicate: pred)) {
            ex.markDeleted()
        }
        if let sd = try find(SDWorkoutTemplate.self, uid: id) { sd.markDeleted() }
        try modelContext.save()
    }

    public func templateExercises(byTemplateId id: String) throws -> [TemplateExercise] {
        let pred = #Predicate<SDTemplateExercise> { $0.templateId == id }
        return try fetchLive(FetchDescriptor(predicate: pred))
            .map(\.asModel)
            .sorted { $0.orderIndex < $1.orderIndex }
    }

    public func insertTemplateExercise(_ exercise: TemplateExercise) throws {
        try upsert(exercise.id, { SDTemplateExercise(exercise) }, { $0.apply(exercise) })
        try modelContext.save()
    }

    public func updateTemplateExercise(_ exercise: TemplateExercise) throws {
        guard let sd = try find(SDTemplateExercise.self, uid: exercise.id) else { return }
        sd.apply(exercise)
        sd.markUpdated()
        try modelContext.save()
    }

    public func deleteTemplateExercise(id: String) throws {
        guard let sd = try find(SDTemplateExercise.self, uid: id) else { return }
        sd.markDeleted()
        try modelContext.save()
    }

    private func workoutTemplateWithExercises(_ sd: SDWorkoutTemplate) throws -> WorkoutTemplate {
        let exercises = try templateExercises(byTemplateId: sd.uid)
        return sd.asModel(exercises: exercises)
    }
}

// MARK: - WorkoutSessionStore

extension SwiftDataStore: WorkoutSessionStore {
    public func allWorkoutSessions() throws -> [WorkoutSession] {
        let sessions = try fetchLive(SDWorkoutSession.self)
        return try sessionsWithSets(sessions)
    }

    public func recentWorkoutSessions(limit: Int) throws -> [WorkoutSession] {
        var d = FetchDescriptor<SDWorkoutSession>(
            predicate: #Predicate { $0.syncDeletedAt == nil },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        d.fetchLimit = limit
        let sessions = try fetchLive(d)
        return try sessionsWithSets(sessions)
    }

    public func workoutSessions(containingExercises exerciseIds: Set<String>) throws -> [WorkoutSession] {
        guard !exerciseIds.isEmpty else { return [] }
        let ids = Array(exerciseIds)
        let setPred = #Predicate<SDSetEntry> { $0.syncDeletedAt == nil && ids.contains($0.exerciseId) }
        let sets = try fetchLive(FetchDescriptor(predicate: setPred)).map(\.asModel)
            .sorted { $0.orderIndex < $1.orderIndex }
        guard !sets.isEmpty else { return [] }
        let grouped = Dictionary(grouping: sets, by: \.sessionId)
        let sessionIds = Array(grouped.keys)
        let sessionPred = #Predicate<SDWorkoutSession> { sessionIds.contains($0.uid) }
        return try fetchLive(FetchDescriptor(predicate: sessionPred))
            .map { $0.asModel(sets: grouped[$0.uid] ?? []) }
    }

    public func workoutSession(byId id: String) throws -> WorkoutSession? {
        guard let sd = try find(SDWorkoutSession.self, uid: id) else { return nil }
        return try sessionsWithSets([sd]).first
    }

    public func insertWorkoutSession(_ session: WorkoutSession) throws {
        try upsert(session.id, { SDWorkoutSession(session) }, { $0.apply(session) })
        for entry in session.sets { try upsert(entry.id, { SDSetEntry(entry) }, { $0.apply(entry) }) }
        try modelContext.save()
    }

    public func updateWorkoutSession(_ session: WorkoutSession) throws {
        guard let sd = try find(SDWorkoutSession.self, uid: session.id) else { return }
        sd.apply(session)
        sd.markUpdated()
        try modelContext.save()
    }

    public func deleteWorkoutSession(id: String) throws {
        let pred = #Predicate<SDSetEntry> { $0.sessionId == id }
        for entry in try fetchLive(FetchDescriptor(predicate: pred)) {
            entry.markDeleted()
        }
        if let sd = try find(SDWorkoutSession.self, uid: id) { sd.markDeleted() }
        try modelContext.save()
    }

    public func setEntries(bySessionId id: String) throws -> [SetEntry] {
        let pred = #Predicate<SDSetEntry> { $0.sessionId == id }
        return try fetchLive(FetchDescriptor(predicate: pred))
            .map(\.asModel)
            .sorted { $0.orderIndex < $1.orderIndex }
    }

    public func insertSetEntry(_ entry: SetEntry) throws {
        try upsert(entry.id, { SDSetEntry(entry) }, { $0.apply(entry) })
        try modelContext.save()
    }

    public func updateSetEntry(_ entry: SetEntry) throws {
        guard let sd = try find(SDSetEntry.self, uid: entry.id) else { return }
        sd.apply(entry)
        sd.markUpdated()
        try modelContext.save()
    }

    public func deleteSetEntry(id: String) throws {
        guard let sd = try find(SDSetEntry.self, uid: id) else { return }
        sd.markDeleted()
        try modelContext.save()
    }

    public func workoutSessionsInRange(start: Date, end: Date) throws -> [WorkoutSession] {
        let pred = #Predicate<SDWorkoutSession> { $0.startedAt >= start && $0.startedAt < end }
        let sessions = try fetchLive(FetchDescriptor(predicate: pred))
        return try sessionsWithSets(sessions)
    }

    private func sessionsWithSets(_ sessions: [SDWorkoutSession]) throws -> [WorkoutSession] {
        guard !sessions.isEmpty else { return [] }
        let ids = sessions.map(\.uid)
        let pred = #Predicate<SDSetEntry> { ids.contains($0.sessionId) }
        let sets = try fetchLive(FetchDescriptor(predicate: pred)).map(\.asModel)
            .sorted { $0.orderIndex < $1.orderIndex }
        let grouped = Dictionary(grouping: sets, by: \.sessionId)
        return sessions.map { $0.asModel(sets: grouped[$0.uid] ?? []) }
    }
}

// MARK: - SleepStore

extension SwiftDataStore: SleepStore {
    public func allSleepEntries() throws -> [SleepEntry] {
        try fetchLive(SDSleepEntry.self).map(\.asModel)
    }

    public func recentSleepEntries(limit: Int) throws -> [SleepEntry] {
        var d = FetchDescriptor<SDSleepEntry>(
            predicate: #Predicate { $0.syncDeletedAt == nil },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        d.fetchLimit = limit
        return try fetchLive(d).map(\.asModel)
    }

    public func sleepEntry(byId id: String) throws -> SleepEntry? {
        try find(SDSleepEntry.self, uid: id)?.asModel
    }

    public func insertSleepEntry(_ entry: SleepEntry) throws {
        try upsert(entry.id, { SDSleepEntry(entry) }, { $0.apply(entry) })
        try modelContext.save()
    }

    public func updateSleepEntry(_ entry: SleepEntry) throws {
        guard let sd = try find(SDSleepEntry.self, uid: entry.id) else { return }
        sd.applyEdit(entry)
        sd.markUpdated()
        try modelContext.save()
    }

    public func deleteSleepEntry(id: String) throws {
        guard let sd = try find(SDSleepEntry.self, uid: id) else { return }
        sd.markDeleted()
        try modelContext.save()
    }

    public func sleepEntriesInRange(start: Date, end: Date) throws -> [SleepEntry] {
        let pred = #Predicate<SDSleepEntry> { $0.startedAt >= start && $0.startedAt < end }
        return try fetchLive(FetchDescriptor(predicate: pred)).map(\.asModel)
    }
}

// MARK: - BodyWeightStore

extension SwiftDataStore: BodyWeightStore {
    public func allBodyWeightEntries() throws -> [BodyWeightEntry] {
        try fetchLive(SDBodyWeightEntry.self).map(\.asModel)
    }

    public func recentBodyWeightEntries(limit: Int) throws -> [BodyWeightEntry] {
        var d = FetchDescriptor<SDBodyWeightEntry>(
            predicate: #Predicate { $0.syncDeletedAt == nil },
            sortBy: [SortDescriptor(\.recordedAt, order: .reverse)])
        d.fetchLimit = limit
        return try fetchLive(d).map(\.asModel)
    }

    public func bodyWeightEntriesInRange(start: Date, end: Date) throws -> [BodyWeightEntry] {
        let pred = #Predicate<SDBodyWeightEntry> {
            $0.syncDeletedAt == nil && $0.recordedAt >= start && $0.recordedAt < end
        }
        return try modelContext.fetch(FetchDescriptor(
            predicate: pred, sortBy: [SortDescriptor(\.recordedAt)])).map(\.asModel)
    }

    public func bodyWeightEntry(byId id: String) throws -> BodyWeightEntry? {
        try find(SDBodyWeightEntry.self, uid: id)?.asModel
    }

    public func insertBodyWeightEntry(_ entry: BodyWeightEntry) throws {
        try upsert(entry.id, { SDBodyWeightEntry(entry) }, { $0.apply(entry) })
        try modelContext.save()
    }

    public func updateBodyWeightEntry(_ entry: BodyWeightEntry) throws {
        guard let sd = try find(SDBodyWeightEntry.self, uid: entry.id) else { return }
        sd.apply(entry)
        sd.markUpdated()
        try modelContext.save()
    }

    public func deleteBodyWeightEntry(id: String) throws {
        guard let sd = try find(SDBodyWeightEntry.self, uid: id) else { return }
        sd.markDeleted()
        try modelContext.save()
    }
}

// MARK: - WaterStore

extension SwiftDataStore: WaterStore {
    public func allWaterDays() throws -> [WaterDay] {
        try fetchLive(SDWaterDay.self).compactMap(\.asModel)
    }

    public func waterDay(on date: LocalDate) throws -> WaterDay? {
        try find(SDWaterDay.self, uid: WaterDay.key(date))?.asModel
    }

    public func waterDays(from start: LocalDate, through end: LocalDate) throws -> [WaterDay] {
        let lo = start.intValue, hi = end.intValue
        let pred = #Predicate<SDWaterDay> {
            $0.syncDeletedAt == nil && $0.dateValue >= lo && $0.dateValue <= hi
        }
        return try modelContext.fetch(FetchDescriptor(
            predicate: pred, sortBy: [SortDescriptor(\.dateValue)])).compactMap(\.asModel)
    }

    public func saveWaterDay(_ day: WaterDay) throws {
        if let existing = try findIncludingTombstoned(SDWaterDay.self, uid: day.id) {
            existing.apply(day)
            if existing.isTombstoned { existing.markRestored() } else { existing.markUpdated() }
        } else {
            let row = SDWaterDay(day)
            row.markUpdated()
            modelContext.insert(row)
        }
        try modelContext.save()
    }

    public func deleteWaterDay(on date: LocalDate) throws {
        guard let sd = try find(SDWaterDay.self, uid: WaterDay.key(date)) else { return }
        sd.markDeleted()
        try modelContext.save()
    }
}

// MARK: - FastingStore

extension SwiftDataStore: FastingStore {
    public func allFastingSessions() throws -> [FastingSession] {
        try fetchLive(FetchDescriptor<SDFastingSession>(sortBy: [SortDescriptor(\.startedAt)])).map(\.asModel)
    }

    public func fastingSession(byId id: String) throws -> FastingSession? {
        try find(SDFastingSession.self, uid: id)?.asModel
    }

    public func saveFastingSession(_ session: FastingSession) throws {
        try upsert(session.id, { SDFastingSession(session) }, { $0.apply(session) })
        try modelContext.save()
    }

    public func deleteFastingSession(id: String) throws {
        guard let sd = try find(SDFastingSession.self, uid: id) else { return }
        sd.markDeleted()
        try modelContext.save()
    }
}

// MARK: - BodyMeasurementStore

extension SwiftDataStore: BodyMeasurementStore {
    public func allBodyMeasurements() throws -> [BodyMeasurementEntry] {
        try fetchLive(FetchDescriptor<SDBodyMeasurement>(sortBy: [SortDescriptor(\.recordedAt)])).map(\.asModel)
    }

    public func bodyMeasurement(byId id: String) throws -> BodyMeasurementEntry? {
        try find(SDBodyMeasurement.self, uid: id)?.asModel
    }

    public func saveBodyMeasurement(_ entry: BodyMeasurementEntry) throws {
        try upsert(entry.id, { SDBodyMeasurement(entry) }, { $0.apply(entry) })
        try modelContext.save()
    }

    public func deleteBodyMeasurement(id: String) throws {
        guard let sd = try find(SDBodyMeasurement.self, uid: id) else { return }
        sd.markDeleted()
        try modelContext.save()
    }
}

// MARK: - ScheduledEventStore

extension SwiftDataStore: ScheduledEventStore {
    public func allScheduledEvents() throws -> [ScheduledEvent] {
        try fetchLive(SDScheduledEvent.self).map(\.asModel)
    }

    public func scheduledEvent(byId id: String) throws -> ScheduledEvent? {
        try find(SDScheduledEvent.self, uid: id)?.asModel
    }

    public func insertScheduledEvent(_ event: ScheduledEvent) throws {
        try upsert(event.id, { SDScheduledEvent(event) }, { $0.apply(event) })
        try modelContext.save()
    }

    public func updateScheduledEvent(_ event: ScheduledEvent) throws {
        guard let sd = try find(SDScheduledEvent.self, uid: event.id) else { return }
        sd.apply(event)
        sd.markUpdated()
        try modelContext.save()
    }

    public func deleteScheduledEvent(id: String) throws {
        guard let sd = try find(SDScheduledEvent.self, uid: id) else { return }
        sd.markDeleted()
        try modelContext.save()
    }

    public func scheduledEventsInRange(start: Date, end: Date) throws -> [ScheduledEvent] {
        let pred = #Predicate<SDScheduledEvent> { $0.scheduledAt >= start && $0.scheduledAt < end }
        return try fetchLive(FetchDescriptor(predicate: pred)).map(\.asModel)
    }

    public func scheduledEvents(byType type: EventType) throws -> [ScheduledEvent] {
        let raw = type.rawValue
        let pred = #Predicate<SDScheduledEvent> { $0.typeValue == raw }
        return try fetchLive(FetchDescriptor(predicate: pred)).map(\.asModel)
    }

    /// Hard delete: a replace primitive used by backup import (BackupService
    /// clears events before restoring), not a user deleting an event. Tombstones
    /// here would suppress the very rows the import then writes back.
    public func deleteAllScheduledEvents() throws {
        try modelContext.delete(model: SDScheduledEvent.self)
        try modelContext.delete(model: SDEventOccurrence.self)
        try modelContext.save()
    }
}

// MARK: - EventOccurrenceStore

extension SwiftDataStore: EventOccurrenceStore {
    public func allEventOccurrences() throws -> [EventOccurrence] {
        try fetchLive(SDEventOccurrence.self).map(\.asModel)
    }

    /// On or after `start` (and before `end`), compared field by field: the row keeps
    /// the civil day as year, month and day.
    public func eventOccurrences(from start: LocalDate, before end: LocalDate?) throws -> [EventOccurrence] {
        let sy = start.year, sm = start.month, sd = start.day
        let onOrAfter = #Predicate<SDEventOccurrence> {
            $0.year > sy || ($0.year == sy && ($0.month > sm || ($0.month == sm && $0.day >= sd)))
        }
        let rows = try fetchLive(FetchDescriptor(predicate: onOrAfter)).map(\.asModel)
        guard let end else { return rows }
        return rows.filter { $0.date < end }
    }

    public func upsertEventOccurrence(_ occurrence: EventOccurrence) throws {
        try upsert(occurrence.id, { SDEventOccurrence(occurrence) }, { $0.apply(occurrence) })
        try modelContext.save()
    }

    public func deleteEventOccurrence(eventId: String, date: LocalDate) throws {
        let uid = EventOccurrence.key(eventId: eventId, date: date)
        guard let sd = try find(SDEventOccurrence.self, uid: uid) else { return }
        sd.markDeleted()
        try modelContext.save()
    }

    public func deleteEventOccurrences(forEvent eventId: String) throws {
        let pred = #Predicate<SDEventOccurrence> { $0.eventId == eventId }
        for sd in try fetchLive(FetchDescriptor(predicate: pred)) { sd.markDeleted() }
        try modelContext.save()
    }
}

// MARK: - Bulk Delete

extension SwiftDataStore {
    /// Hard delete: the local reset primitive behind "delete all data" and the
    /// debug demo seeder. Deliberately NOT tombstoned — an account-level wipe is
    /// one server-side operation in T1b, not 14 tables of tombstones, and the
    /// demo seeder re-inserts rows with the same stable catalog ids immediately
    /// after, which tombstones would hide.
    public func deleteAllData() throws {
        try modelContext.delete(model: SDMealItem.self)
        try modelContext.delete(model: SDMeal.self)
        try modelContext.delete(model: SDMealTemplateItem.self)
        try modelContext.delete(model: SDMealTemplate.self)
        try modelContext.delete(model: SDSetEntry.self)
        try modelContext.delete(model: SDWorkoutSession.self)
        try modelContext.delete(model: SDTemplateExercise.self)
        try modelContext.delete(model: SDWorkoutTemplate.self)
        try modelContext.delete(model: SDFoodItem.self)
        try modelContext.delete(model: SDExercise.self)
        try modelContext.delete(model: SDSleepEntry.self)
        try modelContext.delete(model: SDBodyWeightEntry.self)
        try modelContext.delete(model: SDScheduledEvent.self)
        try modelContext.delete(model: SDEventOccurrence.self)
        try modelContext.delete(model: SDUserProfile.self)
        try modelContext.delete(model: SDWaterDay.self)
        try modelContext.delete(model: SDFastingSession.self)
        try modelContext.delete(model: SDBodyMeasurement.self)
        try modelContext.save()
    }
}

// MARK: - UserProfileStore

extension SwiftDataStore: UserProfileStore {
    public func profile() throws -> UserProfile? {
        let key = "profile"
        let pred = #Predicate<SDUserProfile> { $0.key == key }
        return try fetchLive(FetchDescriptor(predicate: pred)).first?.asModel
    }

    public func saveProfile(_ p: UserProfile) throws {
        let key = "profile"
        let pred = #Predicate<SDUserProfile> { $0.key == key }
        // Deliberately NOT fetchLive: `key` is unique and hardcoded to "profile",
        // so a tombstoned profile must be revived rather than joined by a second
        // row with the same key.
        if let existing = try modelContext.fetch(FetchDescriptor(predicate: pred)).first {
            existing.apply(p)
            existing.markRestored()
        } else {
            let row = SDUserProfile(p)
            row.markUpdated()
            modelContext.insert(row)
        }
        try modelContext.save()
    }

    /// Hard delete, matching `deleteAllData` — this is part of resetting the app,
    /// and the profile is a singleton that `saveProfile` revives on next write.
    public func deleteProfile() throws {
        try modelContext.delete(model: SDUserProfile.self)
        try modelContext.save()
    }
}
