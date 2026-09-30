import Foundation
import Observation
import os
import WellnessModels
import WellnessDomain
import WellnessPersistence

@MainActor @Observable
public final class AnalyticsFeatureStore {
    public private(set) var meals: [Meal] = []
    public private(set) var sessions: [WorkoutSession] = []
    public private(set) var sleepEntries: [SleepEntry] = []
    public private(set) var bodyWeightEntries: [BodyWeightEntry] = []
    /// Full workout history: the baseline a lift's record in the period is judged against.
    public private(set) var allSessions: [WorkoutSession] = []
    public private(set) var isLoading = false

    private let mealStore: any MealStore
    private let sessionStore: any WorkoutSessionStore
    private let sleepStore: any SleepStore
    private let bodyWeightStore: any BodyWeightStore

    public init(
        mealStore: any MealStore,
        sessionStore: any WorkoutSessionStore,
        sleepStore: any SleepStore,
        bodyWeightStore: any BodyWeightStore
    ) {
        self.mealStore = mealStore
        self.sessionStore = sessionStore
        self.sleepStore = sleepStore
        self.bodyWeightStore = bodyWeightStore
    }

    private var generation = 0
    private static let log = Logger(subsystem: "com.matan.wellnessx", category: "analytics")
    /// True after a failed load; the screen shows an alert and resets it (ARC-7).
    public var didFail = false

    /// Loads all four series for `range` and publishes them together. A newer
    /// call (or a cancelled task) supersedes this one, so quickly switching
    /// Year -> Week can never leave year data under "Week" (UI-6).
    public func load(range: ClosedRange<Date>) async {
        generation += 1
        let mine = generation
        isLoading = true
        defer { if mine == generation { isLoading = false } }
        do {
            let m = try await mealStore.mealsInRange(start: range.lowerBound, end: range.upperBound)
            let s = try await sessionStore.workoutSessionsInRange(start: range.lowerBound, end: range.upperBound)
            let sl = try await sleepStore.sleepEntriesInRange(start: range.lowerBound, end: range.upperBound)
            let bw = try await bodyWeightStore.bodyWeightEntriesInRange(
                start: range.lowerBound, end: range.upperBound)
            let all = try await sessionStore.allWorkoutSessions()
            guard mine == generation, !Task.isCancelled else { return }
            meals = m; sessions = s; sleepEntries = sl; bodyWeightEntries = bw; allSessions = all
        } catch {
            guard mine == generation else { return }
            Self.log.error("load analytics failed: \(String(describing: error), privacy: .public)")
            didFail = true
        }
    }
}
