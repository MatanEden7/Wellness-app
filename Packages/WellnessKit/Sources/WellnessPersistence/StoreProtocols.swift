import Foundation
import WellnessModels

public protocol FoodStore: Sendable {
    func allFoods() async throws -> [FoodItem]
    func starterFoods() async throws -> [FoodItem]
    func userFoods() async throws -> [FoodItem]
    func food(byId id: String) async throws -> FoodItem?
    func insertFood(_ food: FoodItem) async throws
    func updateFood(_ food: FoodItem) async throws
    func deleteFood(id: String) async throws
    /// The live food saved with this barcode, if any (barcode scanning, Q1).
    func food(byBarcode barcode: String) async throws -> FoodItem?
    /// Inserts many foods at once (same upsert semantics as `insertFood`). Seeding and
    /// the Tzameret migration add ~4,000 catalog foods; one save instead of one per row.
    func insertFoods(_ foods: [FoodItem]) async throws
    /// Updates many existing foods at once (same semantics as `updateFood`).
    func updateFoods(_ foods: [FoodItem]) async throws
}

extension FoodStore {
    /// Fallback for doubles: one call per food. `SwiftDataStore` saves once.
    public func insertFoods(_ foods: [FoodItem]) async throws {
        for food in foods { try await insertFood(food) }
    }

    public func updateFoods(_ foods: [FoodItem]) async throws {
        for food in foods { try await updateFood(food) }
    }

    /// Fallback for doubles: a scan over every food. `SwiftDataStore` queries instead.
    public func food(byBarcode barcode: String) async throws -> FoodItem? {
        let code = barcode.trimmingCharacters(in: .whitespaces)
        guard !code.isEmpty else { return nil }
        return try await allFoods()
            .filter { $0.barcode == code }
            .max { $0.updatedAt < $1.updatedAt }
    }
}

public protocol MealStore: Sendable {
    func allMeals() async throws -> [Meal]
    func meals(byDate date: Int) async throws -> [Meal]
    func recentMeals(limit: Int) async throws -> [Meal]
    func insertMeal(_ meal: Meal) async throws
    func updateMeal(_ meal: Meal) async throws
    func deleteMeal(id: String) async throws
    func mealItems(byMealId mealId: String) async throws -> [MealItem]
    func insertMealItem(_ item: MealItem) async throws
    func updateMealItem(_ item: MealItem) async throws
    func deleteMealItem(id: String) async throws
    func mealsInRange(start: Date, end: Date) async throws -> [Meal]
    /// One meal with its items (PERF-1: not every meal ever, filtered).
    func meal(byId id: String) async throws -> Meal?
}

public protocol MealTemplateStore: Sendable {
    func allMealTemplates() async throws -> [MealTemplate]
    func mealTemplate(byId id: String) async throws -> MealTemplate?
    func insertMealTemplate(_ template: MealTemplate) async throws
    /// Content edit: name/description only. `origin`, `isFavorite` and
    /// `createdAt` are preserved — use `setMealTemplateFavorite` to star one.
    func updateMealTemplate(_ template: MealTemplate) async throws
    func setMealTemplateFavorite(id: String, isFavorite: Bool) async throws
    func deleteMealTemplate(id: String) async throws
    func mealTemplateItems(byTemplateId id: String) async throws -> [MealTemplateItem]
    func insertMealTemplateItem(_ item: MealTemplateItem) async throws
    func updateMealTemplateItem(_ item: MealTemplateItem) async throws
    func deleteMealTemplateItem(id: String) async throws
}

public protocol ExerciseStore: Sendable {
    func allExercises() async throws -> [Exercise]
    func exercise(byId id: String) async throws -> Exercise?
    func insertExercise(_ exercise: Exercise) async throws
    func updateExercise(_ exercise: Exercise) async throws
    func deleteExercise(id: String) async throws
}

public protocol WorkoutTemplateStore: Sendable {
    func allWorkoutTemplates() async throws -> [WorkoutTemplate]
    func workoutTemplate(byId id: String) async throws -> WorkoutTemplate?
    func insertWorkoutTemplate(_ template: WorkoutTemplate) async throws
    /// Content edit: name/notes only. `origin`, `customRest` and `isFavorite`
    /// are preserved — use `setWorkoutTemplateFavorite` to star one.
    func updateWorkoutTemplate(_ template: WorkoutTemplate) async throws
    func setWorkoutTemplateFavorite(id: String, isFavorite: Bool) async throws
    func deleteWorkoutTemplate(id: String) async throws
    func templateExercises(byTemplateId id: String) async throws -> [TemplateExercise]
    func insertTemplateExercise(_ exercise: TemplateExercise) async throws
    func updateTemplateExercise(_ exercise: TemplateExercise) async throws
    func deleteTemplateExercise(id: String) async throws
}

public protocol WorkoutSessionStore: Sendable {
    func allWorkoutSessions() async throws -> [WorkoutSession]
    func recentWorkoutSessions(limit: Int) async throws -> [WorkoutSession]
    func workoutSession(byId id: String) async throws -> WorkoutSession?
    func insertWorkoutSession(_ session: WorkoutSession) async throws
    func updateWorkoutSession(_ session: WorkoutSession) async throws
    func deleteWorkoutSession(id: String) async throws
    func setEntries(bySessionId id: String) async throws -> [SetEntry]
    func insertSetEntry(_ entry: SetEntry) async throws
    func updateSetEntry(_ entry: SetEntry) async throws
    func deleteSetEntry(id: String) async throws
    func workoutSessionsInRange(start: Date, end: Date) async throws -> [WorkoutSession]
    /// Sessions that include any of `exerciseIds`, each carrying only those
    /// exercises' sets — enough for "last time" without loading every set ever
    /// (PERF-2).
    func workoutSessions(containingExercises exerciseIds: Set<String>) async throws -> [WorkoutSession]
}

public protocol SleepStore: Sendable {
    func allSleepEntries() async throws -> [SleepEntry]
    func recentSleepEntries(limit: Int) async throws -> [SleepEntry]
    func sleepEntry(byId id: String) async throws -> SleepEntry?
    func insertSleepEntry(_ entry: SleepEntry) async throws
    func updateSleepEntry(_ entry: SleepEntry) async throws
    func deleteSleepEntry(id: String) async throws
    func sleepEntriesInRange(start: Date, end: Date) async throws -> [SleepEntry]
}

public protocol BodyWeightStore: Sendable {
    func allBodyWeightEntries() async throws -> [BodyWeightEntry]
    func recentBodyWeightEntries(limit: Int) async throws -> [BodyWeightEntry]
    func bodyWeightEntry(byId id: String) async throws -> BodyWeightEntry?
    func bodyWeightEntriesInRange(start: Date, end: Date) async throws -> [BodyWeightEntry]
    func insertBodyWeightEntry(_ entry: BodyWeightEntry) async throws
    func updateBodyWeightEntry(_ entry: BodyWeightEntry) async throws
    func deleteBodyWeightEntry(id: String) async throws
}

/// Water per day (W3). One record per civil day; saving a day replaces it.
public protocol WaterStore: Sendable {
    func allWaterDays() async throws -> [WaterDay]
    func waterDay(on date: LocalDate) async throws -> WaterDay?
    /// Days from `start` through `end`, both included, oldest first.
    func waterDays(from start: LocalDate, through end: LocalDate) async throws -> [WaterDay]
    /// Insert or replace the day's record (revives a deleted one).
    func saveWaterDay(_ day: WaterDay) async throws
    func deleteWaterDay(on date: LocalDate) async throws
}

/// Intermittent fasts (Pro, schema 5.0.0). Oldest first; saving an id replaces it.
public protocol FastingStore: Sendable {
    func allFastingSessions() async throws -> [FastingSession]
    func fastingSession(byId id: String) async throws -> FastingSession?
    /// Insert or replace (revives a deleted one).
    func saveFastingSession(_ session: FastingSession) async throws
    func deleteFastingSession(id: String) async throws
}

/// Body measurements (Pro, schema 5.0.0). Oldest first; saving an id replaces it.
public protocol BodyMeasurementStore: Sendable {
    func allBodyMeasurements() async throws -> [BodyMeasurementEntry]
    func bodyMeasurement(byId id: String) async throws -> BodyMeasurementEntry?
    /// Insert or replace (revives a deleted one).
    func saveBodyMeasurement(_ entry: BodyMeasurementEntry) async throws
    func deleteBodyMeasurement(id: String) async throws
}

public protocol ScheduledEventStore: Sendable {
    func allScheduledEvents() async throws -> [ScheduledEvent]
    func scheduledEvent(byId id: String) async throws -> ScheduledEvent?
    func insertScheduledEvent(_ event: ScheduledEvent) async throws
    func updateScheduledEvent(_ event: ScheduledEvent) async throws
    func deleteScheduledEvent(id: String) async throws
    func scheduledEventsInRange(start: Date, end: Date) async throws -> [ScheduledEvent]
    func scheduledEvents(byType type: EventType) async throws -> [ScheduledEvent]
    func deleteAllScheduledEvents() async throws
}

/// Per-occurrence state for events (completed / skipped), one record per
/// (eventId, LocalDate).
public protocol EventOccurrenceStore: Sendable {
    func allEventOccurrences() async throws -> [EventOccurrence]
    /// The records dated on or after `start` and, with `end`, before it (BR-4: the
    /// calendar loads a window around today instead of every record ever).
    func eventOccurrences(from start: LocalDate, before end: LocalDate?) async throws -> [EventOccurrence]
    func upsertEventOccurrence(_ occurrence: EventOccurrence) async throws
    func deleteEventOccurrence(eventId: String, date: LocalDate) async throws
    func deleteEventOccurrences(forEvent eventId: String) async throws
}

extension EventOccurrenceStore {
    /// Correct for any store; SwiftData answers it with a query instead.
    public func eventOccurrences(from start: LocalDate, before end: LocalDate?) async throws -> [EventOccurrence] {
        try await allEventOccurrences().filter { record in record.date >= start && (end.map { record.date < $0 } ?? true) }
    }
}

public protocol UserProfileStore: Sendable {
    func profile() async throws -> UserProfile?
    func saveProfile(_ profile: UserProfile) async throws
    func deleteProfile() async throws
}
