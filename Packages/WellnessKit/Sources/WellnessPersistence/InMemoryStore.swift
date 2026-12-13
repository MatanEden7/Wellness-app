import Foundation
import WellnessModels

// These in-memory stores deliberately mirror `SwiftDataStore`, not a naive array:
// insert is an upsert (revives a tombstone), deletes are soft, children live in
// their own normalized table, `recent*` filters tombstones BEFORE applying the
// limit, and `update*` is content-only (it preserves favorites/origin/createdAt/
// sourceEventId). Tests that ran on the old array-backed fakes could not see
// DATA-1, DATA-3 or DATA-5 (TST-1).

/// Insertion-ordered rows with tombstones.
private struct Table<T: Sendable>: Sendable {
    private var order: [String] = []
    private var rows: [String: (value: T, deleted: Bool)] = [:]

    mutating func upsert(_ id: String, _ value: T) {
        if rows[id] == nil { order.append(id) }
        rows[id] = (value, false)
    }

    /// Mutates a live row; no-op if missing or tombstoned.
    mutating func edit(_ id: String, _ change: (inout T) -> Void) {
        guard var row = rows[id], !row.deleted else { return }
        change(&row.value)
        rows[id] = row
    }

    mutating func softDelete(_ id: String) {
        guard var row = rows[id] else { return }
        row.deleted = true
        rows[id] = row
    }

    func live(_ id: String) -> T? {
        guard let row = rows[id], !row.deleted else { return nil }
        return row.value
    }

    var live: [T] { order.compactMap { rows[$0] }.filter { !$0.deleted }.map(\.value) }
}

/// Day-based meal range shared with `SwiftDataStore.mealsInRange` (DATA-4).
struct MealDayRange {
    let startInt: Int
    let endInt: Int
    let endIsBoundary: Bool

    init(start: Date, end: Date, calendar cal: Calendar = .current) {
        func dayInt(_ d: Date) -> Int {
            cal.component(.year, from: d) * 10000
                + cal.component(.month, from: d) * 100
                + cal.component(.day, from: d)
        }
        startInt = dayInt(start)
        endInt = dayInt(end)
        endIsBoundary = cal.startOfDay(for: end) == end
    }

    func contains(_ date: Int) -> Bool {
        date >= startInt && (endIsBoundary ? date < endInt : date <= endInt)
    }
}

public final class InMemoryFoodStore: FoodStore, @unchecked Sendable {
    private var table = Table<FoodItem>()
    public init(_ foods: [FoodItem] = []) { for f in foods { table.upsert(f.id, f) } }

    public func allFoods() async throws -> [FoodItem] { table.live }
    public func starterFoods() async throws -> [FoodItem] { table.live.filter(\.isStarter) }
    public func userFoods() async throws -> [FoodItem] { table.live.filter { !$0.isStarter } }
    public func food(byId id: String) async throws -> FoodItem? { table.live(id) }
    public func insertFood(_ food: FoodItem) async throws { table.upsert(food.id, food) }
    public func updateFood(_ food: FoodItem) async throws { table.edit(food.id) { $0 = food } }
    public func deleteFood(id: String) async throws { table.softDelete(id) }
}

public final class InMemoryMealStore: MealStore, @unchecked Sendable {
    private var meals = Table<Meal>()
    private var items = Table<MealItem>()
    public init() {}

    private func joined(_ m: Meal) -> Meal {
        var m = m
        m.items = items.live.filter { $0.mealId == m.id }
        return m
    }

    public func allMeals() async throws -> [Meal] { meals.live.map(joined) }
    public func meal(byId id: String) async throws -> Meal? {
        meals.live.first { $0.id == id }.map(joined)
    }
    public func meals(byDate date: Int) async throws -> [Meal] {
        meals.live.filter { $0.date == date }.map(joined)
    }
    public func recentMeals(limit: Int) async throws -> [Meal] {
        Array(meals.live.sorted { $0.createdAt > $1.createdAt }.prefix(limit)).map(joined)
    }
    public func insertMeal(_ meal: Meal) async throws {
        var header = meal
        header.items = []
        meals.upsert(meal.id, header)
        for item in meal.items { items.upsert(item.id, item) }
    }
    public func updateMeal(_ meal: Meal) async throws {
        meals.edit(meal.id) {
            $0.date = meal.date; $0.name = meal.name; $0.note = meal.note
            $0.loggedAt = meal.loggedAt; $0.updatedAt = .now
        }
    }
    public func deleteMeal(id: String) async throws {
        for item in items.live where item.mealId == id { items.softDelete(item.id) }
        meals.softDelete(id)
    }
    public func mealItems(byMealId mealId: String) async throws -> [MealItem] {
        items.live.filter { $0.mealId == mealId }
    }
    public func insertMealItem(_ item: MealItem) async throws { items.upsert(item.id, item) }
    public func updateMealItem(_ item: MealItem) async throws { items.edit(item.id) { $0 = item } }
    public func deleteMealItem(id: String) async throws { items.softDelete(id) }
    public func mealsInRange(start: Date, end: Date) async throws -> [Meal] {
        let range = MealDayRange(start: start, end: end)
        return meals.live.filter { range.contains($0.date) }.map(joined)
    }
}

public final class InMemoryMealTemplateStore: MealTemplateStore, @unchecked Sendable {
    private var templates = Table<MealTemplate>()
    private var items = Table<MealTemplateItem>()
    public init() {}

    private func joined(_ t: MealTemplate) -> MealTemplate {
        var t = t
        t.items = items.live.filter { $0.templateId == t.id }
        return t
    }

    public func allMealTemplates() async throws -> [MealTemplate] { templates.live.map(joined) }
    public func mealTemplate(byId id: String) async throws -> MealTemplate? {
        templates.live(id).map(joined)
    }
    public func insertMealTemplate(_ template: MealTemplate) async throws {
        var header = template
        header.items = []
        templates.upsert(template.id, header)
        for item in template.items { items.upsert(item.id, item) }
    }
    public func updateMealTemplate(_ template: MealTemplate) async throws {
        templates.edit(template.id) {
            $0.name = template.name; $0.description = template.description
            $0.updatedAt = .now
        }
    }
    public func setMealTemplateFavorite(id: String, isFavorite: Bool) async throws {
        templates.edit(id) { $0.isFavorite = isFavorite }
    }
    public func deleteMealTemplate(id: String) async throws {
        for item in items.live where item.templateId == id { items.softDelete(item.id) }
        templates.softDelete(id)
    }
    public func mealTemplateItems(byTemplateId id: String) async throws -> [MealTemplateItem] {
        items.live.filter { $0.templateId == id }
    }
    public func insertMealTemplateItem(_ item: MealTemplateItem) async throws { items.upsert(item.id, item) }
    public func updateMealTemplateItem(_ item: MealTemplateItem) async throws { items.edit(item.id) { $0 = item } }
    public func deleteMealTemplateItem(id: String) async throws { items.softDelete(id) }
}

public final class InMemoryExerciseStore: ExerciseStore, @unchecked Sendable {
    private var table = Table<Exercise>()
    public init(_ exercises: [Exercise] = []) { for e in exercises { table.upsert(e.id, e) } }

    public func allExercises() async throws -> [Exercise] { table.live }
    public func exercise(byId id: String) async throws -> Exercise? { table.live(id) }
    public func insertExercise(_ exercise: Exercise) async throws { table.upsert(exercise.id, exercise) }
    public func updateExercise(_ exercise: Exercise) async throws { table.edit(exercise.id) { $0 = exercise } }
    public func deleteExercise(id: String) async throws { table.softDelete(id) }
}

public final class InMemoryWorkoutTemplateStore: WorkoutTemplateStore, @unchecked Sendable {
    private var templates = Table<WorkoutTemplate>()
    private var exercises = Table<TemplateExercise>()
    public init() {}

    private func joined(_ t: WorkoutTemplate) -> WorkoutTemplate {
        var t = t
        t.exercises = exercises.live.filter { $0.templateId == t.id }.sorted { $0.orderIndex < $1.orderIndex }
        return t
    }

    public func allWorkoutTemplates() async throws -> [WorkoutTemplate] { templates.live.map(joined) }
    public func workoutTemplate(byId id: String) async throws -> WorkoutTemplate? {
        templates.live(id).map(joined)
    }
    public func insertWorkoutTemplate(_ template: WorkoutTemplate) async throws {
        var header = template
        header.exercises = []
        templates.upsert(template.id, header)
        for ex in template.exercises { exercises.upsert(ex.id, ex) }
    }
    public func updateWorkoutTemplate(_ template: WorkoutTemplate) async throws {
        templates.edit(template.id) { $0.name = template.name; $0.notes = template.notes }
    }
    public func setWorkoutTemplateFavorite(id: String, isFavorite: Bool) async throws {
        templates.edit(id) { $0.isFavorite = isFavorite }
    }
    public func deleteWorkoutTemplate(id: String) async throws {
        for ex in exercises.live where ex.templateId == id { exercises.softDelete(ex.id) }
        templates.softDelete(id)
    }
    public func templateExercises(byTemplateId id: String) async throws -> [TemplateExercise] {
        exercises.live.filter { $0.templateId == id }.sorted { $0.orderIndex < $1.orderIndex }
    }
    public func insertTemplateExercise(_ exercise: TemplateExercise) async throws { exercises.upsert(exercise.id, exercise) }
    public func updateTemplateExercise(_ exercise: TemplateExercise) async throws { exercises.edit(exercise.id) { $0 = exercise } }
    public func deleteTemplateExercise(id: String) async throws { exercises.softDelete(id) }
}

public final class InMemoryWorkoutSessionStore: WorkoutSessionStore, @unchecked Sendable {
    private var sessions = Table<WorkoutSession>()
    private var entries = Table<SetEntry>()
    public init() {}

    private func joined(_ s: WorkoutSession) -> WorkoutSession {
        var s = s
        s.sets = entries.live.filter { $0.sessionId == s.id }.sorted { $0.orderIndex < $1.orderIndex }
        return s
    }

    public func allWorkoutSessions() async throws -> [WorkoutSession] { sessions.live.map(joined) }
    public func recentWorkoutSessions(limit: Int) async throws -> [WorkoutSession] {
        Array(sessions.live.sorted { $0.startedAt > $1.startedAt }.prefix(limit)).map(joined)
    }
    public func workoutSession(byId id: String) async throws -> WorkoutSession? {
        sessions.live(id).map(joined)
    }
    public func insertWorkoutSession(_ session: WorkoutSession) async throws {
        var header = session
        header.sets = []
        sessions.upsert(session.id, header)
        for e in session.sets { entries.upsert(e.id, e) }
    }
    public func updateWorkoutSession(_ session: WorkoutSession) async throws {
        sessions.edit(session.id) {
            $0.templateId = session.templateId; $0.startedAt = session.startedAt
            $0.endedAt = session.endedAt; $0.note = session.note
            $0.sourceEventId = session.sourceEventId
        }
    }
    public func deleteWorkoutSession(id: String) async throws {
        for e in entries.live where e.sessionId == id { entries.softDelete(e.id) }
        sessions.softDelete(id)
    }
    public func setEntries(bySessionId id: String) async throws -> [SetEntry] {
        entries.live.filter { $0.sessionId == id }.sorted { $0.orderIndex < $1.orderIndex }
    }
    public func insertSetEntry(_ entry: SetEntry) async throws { entries.upsert(entry.id, entry) }
    public func updateSetEntry(_ entry: SetEntry) async throws { entries.edit(entry.id) { $0 = entry } }
    public func deleteSetEntry(id: String) async throws { entries.softDelete(id) }
    public func workoutSessions(containingExercises exerciseIds: Set<String>) async throws -> [WorkoutSession] {
        sessions.live.map(joined).compactMap { s in
            var s = s
            s.sets = s.sets.filter { exerciseIds.contains($0.exerciseId) }
            return s.sets.isEmpty ? nil : s
        }
    }
    public func workoutSessionsInRange(start: Date, end: Date) async throws -> [WorkoutSession] {
        sessions.live.filter { $0.startedAt >= start && $0.startedAt < end }.map(joined)
    }
}

public final class InMemorySleepStore: SleepStore, @unchecked Sendable {
    private var table = Table<SleepEntry>()
    public init() {}

    public func allSleepEntries() async throws -> [SleepEntry] { table.live }
    public func recentSleepEntries(limit: Int) async throws -> [SleepEntry] {
        Array(table.live.sorted { $0.startedAt > $1.startedAt }.prefix(limit))
    }
    public func sleepEntry(byId id: String) async throws -> SleepEntry? { table.live(id) }
    public func insertSleepEntry(_ entry: SleepEntry) async throws { table.upsert(entry.id, entry) }
    public func updateSleepEntry(_ entry: SleepEntry) async throws {
        table.edit(entry.id) {
            $0.startedAt = entry.startedAt; $0.endedAt = entry.endedAt
            $0.quality = entry.quality; $0.note = entry.note
        }
    }
    public func deleteSleepEntry(id: String) async throws { table.softDelete(id) }
    public func sleepEntriesInRange(start: Date, end: Date) async throws -> [SleepEntry] {
        table.live.filter { $0.startedAt >= start && $0.startedAt < end }
    }
}

public final class InMemoryBodyWeightStore: BodyWeightStore, @unchecked Sendable {
    private var table = Table<BodyWeightEntry>()
    public init() {}

    public func allBodyWeightEntries() async throws -> [BodyWeightEntry] { table.live }
    public func recentBodyWeightEntries(limit: Int) async throws -> [BodyWeightEntry] {
        Array(table.live.sorted { $0.recordedAt > $1.recordedAt }.prefix(limit))
    }
    public func bodyWeightEntry(byId id: String) async throws -> BodyWeightEntry? { table.live(id) }
    public func bodyWeightEntriesInRange(start: Date, end: Date) async throws -> [BodyWeightEntry] {
        table.live.filter { $0.recordedAt >= start && $0.recordedAt < end }
            .sorted { $0.recordedAt < $1.recordedAt }
    }
    public func insertBodyWeightEntry(_ entry: BodyWeightEntry) async throws { table.upsert(entry.id, entry) }
    public func updateBodyWeightEntry(_ entry: BodyWeightEntry) async throws { table.edit(entry.id) { $0 = entry } }
    public func deleteBodyWeightEntry(id: String) async throws { table.softDelete(id) }
}

public final class InMemoryWaterStore: WaterStore, @unchecked Sendable {
    private var table = Table<WaterDay>()
    public init() {}

    public func allWaterDays() async throws -> [WaterDay] { table.live }
    public func waterDay(on date: LocalDate) async throws -> WaterDay? { table.live(WaterDay.key(date)) }
    public func waterDays(from start: LocalDate, through end: LocalDate) async throws -> [WaterDay] {
        table.live.filter { $0.date >= start && $0.date <= end }.sorted { $0.date < $1.date }
    }
    public func saveWaterDay(_ day: WaterDay) async throws { table.upsert(day.id, day) }
    public func deleteWaterDay(on date: LocalDate) async throws { table.softDelete(WaterDay.key(date)) }
}

public final class InMemoryFastingStore: FastingStore, @unchecked Sendable {
    private var table = Table<FastingSession>()
    public init() {}

    public func allFastingSessions() async throws -> [FastingSession] {
        table.live.sorted { $0.startedAt < $1.startedAt }
    }
    public func fastingSession(byId id: String) async throws -> FastingSession? { table.live(id) }
    public func saveFastingSession(_ session: FastingSession) async throws { table.upsert(session.id, session) }
    public func deleteFastingSession(id: String) async throws { table.softDelete(id) }
}

public final class InMemoryBodyMeasurementStore: BodyMeasurementStore, @unchecked Sendable {
    private var table = Table<BodyMeasurementEntry>()
    public init() {}

    public func allBodyMeasurements() async throws -> [BodyMeasurementEntry] {
        table.live.sorted { $0.recordedAt < $1.recordedAt }
    }
    public func bodyMeasurement(byId id: String) async throws -> BodyMeasurementEntry? { table.live(id) }
    public func saveBodyMeasurement(_ entry: BodyMeasurementEntry) async throws { table.upsert(entry.id, entry) }
    public func deleteBodyMeasurement(id: String) async throws { table.softDelete(id) }
}

public final class InMemoryScheduledEventStore: ScheduledEventStore, @unchecked Sendable {
    private var table = Table<ScheduledEvent>()
    public init() {}

    public func allScheduledEvents() async throws -> [ScheduledEvent] { table.live }
    public func scheduledEvent(byId id: String) async throws -> ScheduledEvent? { table.live(id) }
    public func insertScheduledEvent(_ event: ScheduledEvent) async throws { table.upsert(event.id, event) }
    public func updateScheduledEvent(_ event: ScheduledEvent) async throws { table.edit(event.id) { $0 = event } }
    public func deleteScheduledEvent(id: String) async throws { table.softDelete(id) }
    public func scheduledEventsInRange(start: Date, end: Date) async throws -> [ScheduledEvent] {
        table.live.filter { $0.scheduledAt >= start && $0.scheduledAt < end }
    }
    public func scheduledEvents(byType type: EventType) async throws -> [ScheduledEvent] {
        table.live.filter { $0.type == type }
    }
    public func deleteAllScheduledEvents() async throws { table = Table<ScheduledEvent>() }
}

public final class InMemoryEventOccurrenceStore: EventOccurrenceStore, @unchecked Sendable {
    private var rows: [String: EventOccurrence] = [:]
    public init() {}

    public func allEventOccurrences() async throws -> [EventOccurrence] { Array(rows.values) }
    public func upsertEventOccurrence(_ occurrence: EventOccurrence) async throws {
        rows[occurrence.id] = occurrence
    }
    public func deleteEventOccurrence(eventId: String, date: LocalDate) async throws {
        rows[EventOccurrence.key(eventId: eventId, date: date)] = nil
    }
    public func deleteEventOccurrences(forEvent eventId: String) async throws {
        rows = rows.filter { $0.value.eventId != eventId }
    }
}

public final class InMemoryUserProfileStore: UserProfileStore, @unchecked Sendable {
    private var stored: UserProfile?
    public init(_ profile: UserProfile? = nil) { self.stored = profile }

    public func profile() async throws -> UserProfile? { stored }
    public func saveProfile(_ profile: UserProfile) async throws { stored = profile }
    public func deleteProfile() async throws { stored = nil }
}
