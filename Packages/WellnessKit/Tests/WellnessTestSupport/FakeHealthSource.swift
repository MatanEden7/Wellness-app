import Foundation
import WellnessModels
import WellnessServices

/// An in-memory Apple Health for tests: canned reads, recorded writes.
public final class FakeHealthSource: HealthDataSource, @unchecked Sendable {
    public var isAvailable: Bool
    public var authorizationError: Error?
    public var summary: HealthDaySummary = .empty
    public var healthWorkouts: [HealthWorkout] = []
    public var sleep: [HealthSleepSample] = []
    public var weights: [HealthWeightSample] = []
    public var body: HealthBodyProfile = .empty

    public private(set) var authorizationRequests = 0
    public private(set) var savedWorkouts: [(start: Date, end: Date)] = []
    public private(set) var savedWeights: [(kg: Double, date: Date)] = []
    public private(set) var savedSleep: [(start: Date, end: Date)] = []
    /// Water written and not taken back, oldest first.
    public private(set) var savedWater: [(ml: Double, date: Date)] = []

    public init(isAvailable: Bool = true) { self.isAvailable = isAvailable }

    public func requestAuthorization() async throws {
        authorizationRequests += 1
        if let authorizationError { throw authorizationError }
    }

    public func daySummary(for day: Date) async throws -> HealthDaySummary { summary }
    public func workouts(from start: Date, to end: Date) async throws -> [HealthWorkout] { healthWorkouts }
    public func sleepSamples(from start: Date, to end: Date) async throws -> [HealthSleepSample] { sleep }
    public func weightSamples(from start: Date, to end: Date) async throws -> [HealthWeightSample] { weights }
    public func bodyProfile() async throws -> HealthBodyProfile { body }

    public func saveWorkout(start: Date, end: Date) async throws { savedWorkouts.append((start, end)) }
    public func saveWeight(kg: Double, at date: Date) async throws { savedWeights.append((kg, date)) }
    public func saveSleep(start: Date, end: Date) async throws { savedSleep.append((start, end)) }
    public func saveWater(ml: Double, at date: Date) async throws { savedWater.append((ml, date)) }
    public func removeLatestWater(from start: Date, to end: Date) async throws {
        if let i = savedWater.lastIndex(where: { $0.date >= start && $0.date < end }) { savedWater.remove(at: i) }
    }
}
