import Foundation
import WellnessModels

/// Apple Health, behind a protocol so stores and tests never touch HealthKit.
/// Reads cover what the iPhone and Apple Watch record; writes are the user's own
/// logs from this app.
public protocol HealthDataSource: Sendable {
    /// False on devices without Health (iPad, Mac, simulator without data).
    var isAvailable: Bool { get }

    /// Shows the system permission sheet (only the first time per data type).
    func requestAuthorization() async throws

    func daySummary(for day: Date) async throws -> HealthDaySummary
    func workouts(from start: Date, to end: Date) async throws -> [HealthWorkout]
    func sleepSamples(from start: Date, to end: Date) async throws -> [HealthSleepSample]
    func weightSamples(from start: Date, to end: Date) async throws -> [HealthWeightSample]
    /// Sex, birth date, latest height and weight (O-3). Read-only.
    func bodyProfile() async throws -> HealthBodyProfile

    func saveWorkout(start: Date, end: Date) async throws
    func saveWeight(kg: Double, at date: Date) async throws
    func saveSleep(start: Date, end: Date) async throws
    /// One glass of water as dietary water (W3).
    func saveWater(ml: Double, at date: Date) async throws
    /// Takes back the newest water sample this app wrote in `start..<end` (a −1 glass).
    func removeLatestWater(from start: Date, to end: Date) async throws
}

extension HealthDataSource {
    /// Sources that can't read the body profile report nothing.
    public func bodyProfile() async throws -> HealthBodyProfile { .empty }
    /// Sources that can't write water ignore it.
    public func saveWater(ml: Double, at date: Date) async throws {}
    public func removeLatestWater(from start: Date, to end: Date) async throws {}
}
