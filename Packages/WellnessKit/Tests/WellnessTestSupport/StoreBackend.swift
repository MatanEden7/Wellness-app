import Foundation
import WellnessPersistence

/// Which implementation of the store protocols a contract test runs against.
/// SwiftData is the reference; the in-memory doubles are trusted only because the
/// contract suite holds them to the same behaviour.
public enum StoreBackend: String, CaseIterable, Sendable, CustomStringConvertible {
    case swiftData, inMemory

    public var description: String { rawValue }
}

/// One store per protocol the app depends on, all from the same backend.
public struct StoreSet: Sendable {
    public let foods: any FoodStore
    public let meals: any MealStore
    public let mealTemplates: any MealTemplateStore
    public let exercises: any ExerciseStore
    public let workoutTemplates: any WorkoutTemplateStore
    public let sessions: any WorkoutSessionStore
    public let sleep: any SleepStore
    public let bodyWeight: any BodyWeightStore
    public let events: any ScheduledEventStore
    public let occurrences: any EventOccurrenceStore
    public let profile: any UserProfileStore
    public let water: any WaterStore
    public let fasting: any FastingStore
    public let measurements: any BodyMeasurementStore
}

extension StoreBackend {
    /// `.swiftData` is one in-memory `SwiftDataStore` used for every protocol;
    /// `.inMemory` is the `InMemory…Store` doubles.
    public func makeStores() throws -> StoreSet {
        switch self {
        case .swiftData:
            let data = SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
            return StoreSet(
                foods: data, meals: data, mealTemplates: data, exercises: data,
                workoutTemplates: data, sessions: data, sleep: data, bodyWeight: data,
                events: data, occurrences: data, profile: data, water: data,
                fasting: data, measurements: data)
        case .inMemory:
            return StoreSet(
                foods: InMemoryFoodStore(), meals: InMemoryMealStore(),
                mealTemplates: InMemoryMealTemplateStore(), exercises: InMemoryExerciseStore(),
                workoutTemplates: InMemoryWorkoutTemplateStore(),
                sessions: InMemoryWorkoutSessionStore(), sleep: InMemorySleepStore(),
                bodyWeight: InMemoryBodyWeightStore(), events: InMemoryScheduledEventStore(),
                occurrences: InMemoryEventOccurrenceStore(), profile: InMemoryUserProfileStore(),
                water: InMemoryWaterStore(), fasting: InMemoryFastingStore(),
                measurements: InMemoryBodyMeasurementStore())
        }
    }
}
