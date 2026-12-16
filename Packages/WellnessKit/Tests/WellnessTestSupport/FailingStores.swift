import Foundation
import WellnessModels
import WellnessPersistence

// GENERATED shape: one method per store-protocol requirement. Regenerate (or hand-extend)
// when StoreProtocols.swift changes; the conformance below fails to compile until you do.

/// What every injected store throws.
public struct InjectedFailure: Error, LocalizedError, Equatable, Sendable {
    public init() {}
    public var errorDescription: String? { "injected failure" }
}

/// Every method throws `InjectedFailure`. For tests where the very first persistence
/// call must fail.
public struct FailingStores: FoodStore, MealStore, MealTemplateStore, ExerciseStore, WorkoutTemplateStore, WorkoutSessionStore, SleepStore, BodyWeightStore, ScheduledEventStore, EventOccurrenceStore, UserProfileStore {
    public init() {}

    public func allFoods() async throws -> [FoodItem] { throw InjectedFailure() }
    public func starterFoods() async throws -> [FoodItem] { throw InjectedFailure() }
    public func userFoods() async throws -> [FoodItem] { throw InjectedFailure() }
    public func food(byId id: String) async throws -> FoodItem? { throw InjectedFailure() }
    public func insertFood(_ food: FoodItem) async throws { throw InjectedFailure() }
    public func updateFood(_ food: FoodItem) async throws { throw InjectedFailure() }
    public func deleteFood(id: String) async throws { throw InjectedFailure() }
    public func allMeals() async throws -> [Meal] { throw InjectedFailure() }
    public func meals(byDate date: Int) async throws -> [Meal] { throw InjectedFailure() }
    public func recentMeals(limit: Int) async throws -> [Meal] { throw InjectedFailure() }
    public func insertMeal(_ meal: Meal) async throws { throw InjectedFailure() }
    public func updateMeal(_ meal: Meal) async throws { throw InjectedFailure() }
    public func deleteMeal(id: String) async throws { throw InjectedFailure() }
    public func mealItems(byMealId mealId: String) async throws -> [MealItem] { throw InjectedFailure() }
    public func insertMealItem(_ item: MealItem) async throws { throw InjectedFailure() }
    public func updateMealItem(_ item: MealItem) async throws { throw InjectedFailure() }
    public func deleteMealItem(id: String) async throws { throw InjectedFailure() }
    public func mealsInRange(start: Date, end: Date) async throws -> [Meal] { throw InjectedFailure() }
    public func meal(byId id: String) async throws -> Meal? { throw InjectedFailure() }
    public func allMealTemplates() async throws -> [MealTemplate] { throw InjectedFailure() }
    public func mealTemplate(byId id: String) async throws -> MealTemplate? { throw InjectedFailure() }
    public func insertMealTemplate(_ template: MealTemplate) async throws { throw InjectedFailure() }
    public func updateMealTemplate(_ template: MealTemplate) async throws { throw InjectedFailure() }
    public func setMealTemplateFavorite(id: String, isFavorite: Bool) async throws { throw InjectedFailure() }
    public func deleteMealTemplate(id: String) async throws { throw InjectedFailure() }
    public func mealTemplateItems(byTemplateId id: String) async throws -> [MealTemplateItem] { throw InjectedFailure() }
    public func insertMealTemplateItem(_ item: MealTemplateItem) async throws { throw InjectedFailure() }
    public func updateMealTemplateItem(_ item: MealTemplateItem) async throws { throw InjectedFailure() }
    public func deleteMealTemplateItem(id: String) async throws { throw InjectedFailure() }
    public func allExercises() async throws -> [Exercise] { throw InjectedFailure() }
    public func exercise(byId id: String) async throws -> Exercise? { throw InjectedFailure() }
    public func insertExercise(_ exercise: Exercise) async throws { throw InjectedFailure() }
    public func updateExercise(_ exercise: Exercise) async throws { throw InjectedFailure() }
    public func deleteExercise(id: String) async throws { throw InjectedFailure() }
    public func allWorkoutTemplates() async throws -> [WorkoutTemplate] { throw InjectedFailure() }
    public func workoutTemplate(byId id: String) async throws -> WorkoutTemplate? { throw InjectedFailure() }
    public func insertWorkoutTemplate(_ template: WorkoutTemplate) async throws { throw InjectedFailure() }
    public func updateWorkoutTemplate(_ template: WorkoutTemplate) async throws { throw InjectedFailure() }
    public func setWorkoutTemplateFavorite(id: String, isFavorite: Bool) async throws { throw InjectedFailure() }
    public func deleteWorkoutTemplate(id: String) async throws { throw InjectedFailure() }
    public func templateExercises(byTemplateId id: String) async throws -> [TemplateExercise] { throw InjectedFailure() }
    public func insertTemplateExercise(_ exercise: TemplateExercise) async throws { throw InjectedFailure() }
    public func updateTemplateExercise(_ exercise: TemplateExercise) async throws { throw InjectedFailure() }
    public func deleteTemplateExercise(id: String) async throws { throw InjectedFailure() }
    public func allWorkoutSessions() async throws -> [WorkoutSession] { throw InjectedFailure() }
    public func recentWorkoutSessions(limit: Int) async throws -> [WorkoutSession] { throw InjectedFailure() }
    public func workoutSession(byId id: String) async throws -> WorkoutSession? { throw InjectedFailure() }
    public func insertWorkoutSession(_ session: WorkoutSession) async throws { throw InjectedFailure() }
    public func updateWorkoutSession(_ session: WorkoutSession) async throws { throw InjectedFailure() }
    public func deleteWorkoutSession(id: String) async throws { throw InjectedFailure() }
    public func setEntries(bySessionId id: String) async throws -> [SetEntry] { throw InjectedFailure() }
    public func insertSetEntry(_ entry: SetEntry) async throws { throw InjectedFailure() }
    public func updateSetEntry(_ entry: SetEntry) async throws { throw InjectedFailure() }
    public func deleteSetEntry(id: String) async throws { throw InjectedFailure() }
    public func workoutSessionsInRange(start: Date, end: Date) async throws -> [WorkoutSession] { throw InjectedFailure() }
    public func workoutSessions(containingExercises exerciseIds: Set<String>) async throws -> [WorkoutSession] { throw InjectedFailure() }
    public func allSleepEntries() async throws -> [SleepEntry] { throw InjectedFailure() }
    public func recentSleepEntries(limit: Int) async throws -> [SleepEntry] { throw InjectedFailure() }
    public func sleepEntry(byId id: String) async throws -> SleepEntry? { throw InjectedFailure() }
    public func insertSleepEntry(_ entry: SleepEntry) async throws { throw InjectedFailure() }
    public func updateSleepEntry(_ entry: SleepEntry) async throws { throw InjectedFailure() }
    public func deleteSleepEntry(id: String) async throws { throw InjectedFailure() }
    public func sleepEntriesInRange(start: Date, end: Date) async throws -> [SleepEntry] { throw InjectedFailure() }
    public func allBodyWeightEntries() async throws -> [BodyWeightEntry] { throw InjectedFailure() }
    public func recentBodyWeightEntries(limit: Int) async throws -> [BodyWeightEntry] { throw InjectedFailure() }
    public func bodyWeightEntry(byId id: String) async throws -> BodyWeightEntry? { throw InjectedFailure() }
    public func bodyWeightEntriesInRange(start: Date, end: Date) async throws -> [BodyWeightEntry] { throw InjectedFailure() }
    public func insertBodyWeightEntry(_ entry: BodyWeightEntry) async throws { throw InjectedFailure() }
    public func updateBodyWeightEntry(_ entry: BodyWeightEntry) async throws { throw InjectedFailure() }
    public func deleteBodyWeightEntry(id: String) async throws { throw InjectedFailure() }
    public func allScheduledEvents() async throws -> [ScheduledEvent] { throw InjectedFailure() }
    public func scheduledEvent(byId id: String) async throws -> ScheduledEvent? { throw InjectedFailure() }
    public func insertScheduledEvent(_ event: ScheduledEvent) async throws { throw InjectedFailure() }
    public func updateScheduledEvent(_ event: ScheduledEvent) async throws { throw InjectedFailure() }
    public func deleteScheduledEvent(id: String) async throws { throw InjectedFailure() }
    public func scheduledEventsInRange(start: Date, end: Date) async throws -> [ScheduledEvent] { throw InjectedFailure() }
    public func scheduledEvents(byType type: EventType) async throws -> [ScheduledEvent] { throw InjectedFailure() }
    public func deleteAllScheduledEvents() async throws { throw InjectedFailure() }
    public func allEventOccurrences() async throws -> [EventOccurrence] { throw InjectedFailure() }
    public func upsertEventOccurrence(_ occurrence: EventOccurrence) async throws { throw InjectedFailure() }
    public func deleteEventOccurrence(eventId: String, date: LocalDate) async throws { throw InjectedFailure() }
    public func deleteEventOccurrences(forEvent eventId: String) async throws { throw InjectedFailure() }
    public func profile() async throws -> UserProfile? { throw InjectedFailure() }
    public func saveProfile(_ profile: UserProfile) async throws { throw InjectedFailure() }
    public func deleteProfile() async throws { throw InjectedFailure() }
}

/// Delegates to a real `SwiftDataStore` until `failing` is switched on, then every
/// call throws `InjectedFailure`. Switch it back off and the data is all still there,
/// so a test can assert "the failed write left no trace".
public final class FlakyStores: FoodStore, MealStore, MealTemplateStore, ExerciseStore, WorkoutTemplateStore, WorkoutSessionStore, SleepStore, BodyWeightStore, ScheduledEventStore, EventOccurrenceStore, UserProfileStore, @unchecked Sendable {
    fileprivate let base: SwiftDataStore
    private let lock = NSLock()
    private var isFailing = false

    public init(wrapping base: SwiftDataStore) { self.base = base }

    public var failing: Bool {
        get { lock.withLock { isFailing } }
        set { lock.withLock { isFailing = newValue } }
    }

    private var itemInsertsLeft: Int?
    /// Lets this many more meal-item inserts through, then `insertMealItem` throws
    /// (everything else keeps working): a write that fails part-way. Nil = off.
    public var failMealItemInsertsAfter: Int? {
        get { lock.withLock { itemInsertsLeft } }
        set { lock.withLock { itemInsertsLeft = newValue } }
    }

    fileprivate func itemInsertGate() throws {
        try lock.withLock {
            guard let left = itemInsertsLeft else { return }
            if left <= 0 { throw InjectedFailure() }
            itemInsertsLeft = left - 1
        }
    }

    fileprivate func gate() throws {
        if failing { throw InjectedFailure() }
    }

    public func allFoods() async throws -> [FoodItem] { try gate(); return try await base.allFoods() }
    public func starterFoods() async throws -> [FoodItem] { try gate(); return try await base.starterFoods() }
    public func userFoods() async throws -> [FoodItem] { try gate(); return try await base.userFoods() }
    public func food(byId id: String) async throws -> FoodItem? { try gate(); return try await base.food(byId: id) }
    public func insertFood(_ food: FoodItem) async throws { try gate(); try await base.insertFood(food) }
    public func updateFood(_ food: FoodItem) async throws { try gate(); try await base.updateFood(food) }
    public func deleteFood(id: String) async throws { try gate(); try await base.deleteFood(id: id) }
    public func allMeals() async throws -> [Meal] { try gate(); return try await base.allMeals() }
    public func meals(byDate date: Int) async throws -> [Meal] { try gate(); return try await base.meals(byDate: date) }
    public func recentMeals(limit: Int) async throws -> [Meal] { try gate(); return try await base.recentMeals(limit: limit) }
    public func insertMeal(_ meal: Meal) async throws { try gate(); try await base.insertMeal(meal) }
    public func updateMeal(_ meal: Meal) async throws { try gate(); try await base.updateMeal(meal) }
    public func deleteMeal(id: String) async throws { try gate(); try await base.deleteMeal(id: id) }
    public func mealItems(byMealId mealId: String) async throws -> [MealItem] { try gate(); return try await base.mealItems(byMealId: mealId) }
    public func insertMealItem(_ item: MealItem) async throws { try gate(); try itemInsertGate(); try await base.insertMealItem(item) }
    public func updateMealItem(_ item: MealItem) async throws { try gate(); try await base.updateMealItem(item) }
    public func deleteMealItem(id: String) async throws { try gate(); try await base.deleteMealItem(id: id) }
    public func mealsInRange(start: Date, end: Date) async throws -> [Meal] { try gate(); return try await base.mealsInRange(start: start, end: end) }
    public func meal(byId id: String) async throws -> Meal? { try gate(); return try await base.meal(byId: id) }
    public func allMealTemplates() async throws -> [MealTemplate] { try gate(); return try await base.allMealTemplates() }
    public func mealTemplate(byId id: String) async throws -> MealTemplate? { try gate(); return try await base.mealTemplate(byId: id) }
    public func insertMealTemplate(_ template: MealTemplate) async throws { try gate(); try await base.insertMealTemplate(template) }
    public func updateMealTemplate(_ template: MealTemplate) async throws { try gate(); try await base.updateMealTemplate(template) }
    public func setMealTemplateFavorite(id: String, isFavorite: Bool) async throws { try gate(); try await base.setMealTemplateFavorite(id: id, isFavorite: isFavorite) }
    public func deleteMealTemplate(id: String) async throws { try gate(); try await base.deleteMealTemplate(id: id) }
    public func mealTemplateItems(byTemplateId id: String) async throws -> [MealTemplateItem] { try gate(); return try await base.mealTemplateItems(byTemplateId: id) }
    public func insertMealTemplateItem(_ item: MealTemplateItem) async throws { try gate(); try await base.insertMealTemplateItem(item) }
    public func updateMealTemplateItem(_ item: MealTemplateItem) async throws { try gate(); try await base.updateMealTemplateItem(item) }
    public func deleteMealTemplateItem(id: String) async throws { try gate(); try await base.deleteMealTemplateItem(id: id) }
    public func allExercises() async throws -> [Exercise] { try gate(); return try await base.allExercises() }
    public func exercise(byId id: String) async throws -> Exercise? { try gate(); return try await base.exercise(byId: id) }
    public func insertExercise(_ exercise: Exercise) async throws { try gate(); try await base.insertExercise(exercise) }
    public func updateExercise(_ exercise: Exercise) async throws { try gate(); try await base.updateExercise(exercise) }
    public func deleteExercise(id: String) async throws { try gate(); try await base.deleteExercise(id: id) }
    public func allWorkoutTemplates() async throws -> [WorkoutTemplate] { try gate(); return try await base.allWorkoutTemplates() }
    public func workoutTemplate(byId id: String) async throws -> WorkoutTemplate? { try gate(); return try await base.workoutTemplate(byId: id) }
    public func insertWorkoutTemplate(_ template: WorkoutTemplate) async throws { try gate(); try await base.insertWorkoutTemplate(template) }
    public func updateWorkoutTemplate(_ template: WorkoutTemplate) async throws { try gate(); try await base.updateWorkoutTemplate(template) }
    public func setWorkoutTemplateFavorite(id: String, isFavorite: Bool) async throws { try gate(); try await base.setWorkoutTemplateFavorite(id: id, isFavorite: isFavorite) }
    public func deleteWorkoutTemplate(id: String) async throws { try gate(); try await base.deleteWorkoutTemplate(id: id) }
    public func templateExercises(byTemplateId id: String) async throws -> [TemplateExercise] { try gate(); return try await base.templateExercises(byTemplateId: id) }
    public func insertTemplateExercise(_ exercise: TemplateExercise) async throws { try gate(); try await base.insertTemplateExercise(exercise) }
    public func updateTemplateExercise(_ exercise: TemplateExercise) async throws { try gate(); try await base.updateTemplateExercise(exercise) }
    public func deleteTemplateExercise(id: String) async throws { try gate(); try await base.deleteTemplateExercise(id: id) }
    public func allWorkoutSessions() async throws -> [WorkoutSession] { try gate(); return try await base.allWorkoutSessions() }
    public func recentWorkoutSessions(limit: Int) async throws -> [WorkoutSession] { try gate(); return try await base.recentWorkoutSessions(limit: limit) }
    public func workoutSession(byId id: String) async throws -> WorkoutSession? { try gate(); return try await base.workoutSession(byId: id) }
    public func insertWorkoutSession(_ session: WorkoutSession) async throws { try gate(); try await base.insertWorkoutSession(session) }
    public func updateWorkoutSession(_ session: WorkoutSession) async throws { try gate(); try await base.updateWorkoutSession(session) }
    public func deleteWorkoutSession(id: String) async throws { try gate(); try await base.deleteWorkoutSession(id: id) }
    public func setEntries(bySessionId id: String) async throws -> [SetEntry] { try gate(); return try await base.setEntries(bySessionId: id) }
    public func insertSetEntry(_ entry: SetEntry) async throws { try gate(); try await base.insertSetEntry(entry) }
    public func updateSetEntry(_ entry: SetEntry) async throws { try gate(); try await base.updateSetEntry(entry) }
    public func deleteSetEntry(id: String) async throws { try gate(); try await base.deleteSetEntry(id: id) }
    public func workoutSessionsInRange(start: Date, end: Date) async throws -> [WorkoutSession] { try gate(); return try await base.workoutSessionsInRange(start: start, end: end) }
    public func workoutSessions(containingExercises exerciseIds: Set<String>) async throws -> [WorkoutSession] { try gate(); return try await base.workoutSessions(containingExercises: exerciseIds) }
    public func allSleepEntries() async throws -> [SleepEntry] { try gate(); return try await base.allSleepEntries() }
    public func recentSleepEntries(limit: Int) async throws -> [SleepEntry] { try gate(); return try await base.recentSleepEntries(limit: limit) }
    public func sleepEntry(byId id: String) async throws -> SleepEntry? { try gate(); return try await base.sleepEntry(byId: id) }
    public func insertSleepEntry(_ entry: SleepEntry) async throws { try gate(); try await base.insertSleepEntry(entry) }
    public func updateSleepEntry(_ entry: SleepEntry) async throws { try gate(); try await base.updateSleepEntry(entry) }
    public func deleteSleepEntry(id: String) async throws { try gate(); try await base.deleteSleepEntry(id: id) }
    public func sleepEntriesInRange(start: Date, end: Date) async throws -> [SleepEntry] { try gate(); return try await base.sleepEntriesInRange(start: start, end: end) }
    public func allBodyWeightEntries() async throws -> [BodyWeightEntry] { try gate(); return try await base.allBodyWeightEntries() }
    public func recentBodyWeightEntries(limit: Int) async throws -> [BodyWeightEntry] { try gate(); return try await base.recentBodyWeightEntries(limit: limit) }
    public func bodyWeightEntry(byId id: String) async throws -> BodyWeightEntry? { try gate(); return try await base.bodyWeightEntry(byId: id) }
    public func bodyWeightEntriesInRange(start: Date, end: Date) async throws -> [BodyWeightEntry] { try gate(); return try await base.bodyWeightEntriesInRange(start: start, end: end) }
    public func insertBodyWeightEntry(_ entry: BodyWeightEntry) async throws { try gate(); try await base.insertBodyWeightEntry(entry) }
    public func updateBodyWeightEntry(_ entry: BodyWeightEntry) async throws { try gate(); try await base.updateBodyWeightEntry(entry) }
    public func deleteBodyWeightEntry(id: String) async throws { try gate(); try await base.deleteBodyWeightEntry(id: id) }
    public func allScheduledEvents() async throws -> [ScheduledEvent] { try gate(); return try await base.allScheduledEvents() }
    public func scheduledEvent(byId id: String) async throws -> ScheduledEvent? { try gate(); return try await base.scheduledEvent(byId: id) }
    public func insertScheduledEvent(_ event: ScheduledEvent) async throws { try gate(); try await base.insertScheduledEvent(event) }
    public func updateScheduledEvent(_ event: ScheduledEvent) async throws { try gate(); try await base.updateScheduledEvent(event) }
    public func deleteScheduledEvent(id: String) async throws { try gate(); try await base.deleteScheduledEvent(id: id) }
    public func scheduledEventsInRange(start: Date, end: Date) async throws -> [ScheduledEvent] { try gate(); return try await base.scheduledEventsInRange(start: start, end: end) }
    public func scheduledEvents(byType type: EventType) async throws -> [ScheduledEvent] { try gate(); return try await base.scheduledEvents(byType: type) }
    public func deleteAllScheduledEvents() async throws { try gate(); try await base.deleteAllScheduledEvents() }
    public func allEventOccurrences() async throws -> [EventOccurrence] { try gate(); return try await base.allEventOccurrences() }
    public func upsertEventOccurrence(_ occurrence: EventOccurrence) async throws { try gate(); try await base.upsertEventOccurrence(occurrence) }
    public func deleteEventOccurrence(eventId: String, date: LocalDate) async throws { try gate(); try await base.deleteEventOccurrence(eventId: eventId, date: date) }
    public func deleteEventOccurrences(forEvent eventId: String) async throws { try gate(); try await base.deleteEventOccurrences(forEvent: eventId) }
    public func profile() async throws -> UserProfile? { try gate(); return try await base.profile() }
    public func saveProfile(_ profile: UserProfile) async throws { try gate(); try await base.saveProfile(profile) }
    public func deleteProfile() async throws { try gate(); try await base.deleteProfile() }
}

// The Pro and water tables (schema 4.0.0 and 5.0.0), on the same switch.
extension FlakyStores: WaterStore, FastingStore, BodyMeasurementStore {
    public func allWaterDays() async throws -> [WaterDay] { try gate(); return try await base.allWaterDays() }
    public func waterDay(on date: LocalDate) async throws -> WaterDay? { try gate(); return try await base.waterDay(on: date) }
    public func waterDays(from start: LocalDate, through end: LocalDate) async throws -> [WaterDay] { try gate(); return try await base.waterDays(from: start, through: end) }
    public func saveWaterDay(_ day: WaterDay) async throws { try gate(); try await base.saveWaterDay(day) }
    public func deleteWaterDay(on date: LocalDate) async throws { try gate(); try await base.deleteWaterDay(on: date) }
    public func allFastingSessions() async throws -> [FastingSession] { try gate(); return try await base.allFastingSessions() }
    public func fastingSession(byId id: String) async throws -> FastingSession? { try gate(); return try await base.fastingSession(byId: id) }
    public func saveFastingSession(_ session: FastingSession) async throws { try gate(); try await base.saveFastingSession(session) }
    public func deleteFastingSession(id: String) async throws { try gate(); try await base.deleteFastingSession(id: id) }
    public func allBodyMeasurements() async throws -> [BodyMeasurementEntry] { try gate(); return try await base.allBodyMeasurements() }
    public func bodyMeasurement(byId id: String) async throws -> BodyMeasurementEntry? { try gate(); return try await base.bodyMeasurement(byId: id) }
    public func saveBodyMeasurement(_ entry: BodyMeasurementEntry) async throws { try gate(); try await base.saveBodyMeasurement(entry) }
    public func deleteBodyMeasurement(id: String) async throws { try gate(); try await base.deleteBodyMeasurement(id: id) }
}
