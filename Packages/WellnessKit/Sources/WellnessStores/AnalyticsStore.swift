import Foundation
import Observation
import os
import WellnessModels
import WellnessDomain
import WellnessPersistence
import WellnessServices

@MainActor @Observable
public final class AnalyticsFeatureStore {
    public private(set) var meals: [Meal] = []
    public private(set) var sessions: [WorkoutSession] = []
    public private(set) var sleepEntries: [SleepEntry] = []
    public private(set) var bodyWeightEntries: [BodyWeightEntry] = []
    /// Full workout history: the baseline a lift's record in the period is judged against.
    public private(set) var allSessions: [WorkoutSession] = []
    public private(set) var isLoading = false
    /// Top insights over the last four weeks (`RecentInsights`), whatever range the
    /// charts show.
    public private(set) var insights: [Insight] = []
    /// How close a new user is to their first insight; nil until loaded.
    public private(set) var insightReadiness: InsightReadiness?
    /// Real expenditure from the same four weeks (`AdaptiveExpenditure`); nil until
    /// there is enough logging and weighing to trust it.
    public private(set) var energyEstimate: EnergyEstimate?
    /// The most recent weigh-in ever, for the Dashboard's weight card.
    public private(set) var latestWeight: BodyWeightEntry?

    /// Apple Health nights and weigh-ins (`HealthFeatureStore`), merged into every
    /// load so charts, insights and the adaptive target see them too.
    public var importedSleep: [SleepEntry] = []
    public var importedWeighIns: [BodyWeightEntry] = []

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
    /// `includeAllTime: false` keeps the loaded all-time history (the strength
    /// baseline): switching Week / Month / Year doesn't reread every session (PERF-2).
    public func load(range: ClosedRange<Date>, includeAllTime: Bool = true) async {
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
            let all = includeAllTime ? try await sessionStore.allWorkoutSessions() : allSessions
            guard mine == generation, !Task.isCancelled else { return }
            meals = m; sessions = s; allSessions = all
            sleepEntries = mergedSleep(sl, range.lowerBound, range.upperBound)
            bodyWeightEntries = mergedWeighIns(bw, range.lowerBound, range.upperBound)
        } catch {
            guard mine == generation else { return }
            Self.log.error("load analytics failed: \(String(describing: error), privacy: .public)")
            didFail = true
        }
    }

    private var insightGeneration = 0

    /// Takes a dismissed insight off the card at once; the next `loadInsights`
    /// (with the stored dismissals) fills its place.
    public func hideInsight(_ insight: Insight) {
        insights.removeAll { InsightDismissals.key($0) == InsightDismissals.key(insight) }
    }

    /// Recomputes `insights` from the last `RecentInsights.windowDays` days. A failed
    /// read leaves the previous insights in place: they are a hint, not data the user
    /// entered, so an alert would be noise.
    public func loadInsights(
        exercises: [Exercise], targets: GoalTargets, profile: UserProfile? = nil, now: Date = .now,
        dismissals: InsightDismissals = InsightDismissals(), includeDeep: Bool = false,
        areas: AreaChoices = .allOn
    ) async {
        insightGeneration += 1
        let mine = insightGeneration
        let window = RecentInsights.window(now: now)
        do {
            let m = try await mealStore.mealsInRange(start: window.start, end: window.endExclusive)
            let s = try await sessionStore.workoutSessionsInRange(start: window.start, end: window.endExclusive)
            let sl = mergedSleep(
                try await sleepStore.sleepEntriesInRange(start: window.start, end: window.endExclusive),
                window.start, window.endExclusive)
            let bw = mergedWeighIns(
                try await bodyWeightStore.bodyWeightEntriesInRange(start: window.start, end: window.endExclusive),
                window.start, window.endExclusive)
            let latest = HealthMerge.weighIns(
                logged: try await bodyWeightStore.allBodyWeightEntries(), imported: importedWeighIns
            ).first
            // Deep insights (Pro, I-7) read twelve weeks; the free card never does.
            let deep = includeDeep
                ? await snapshot(in: DeepInsights.window(now: now), exercises: exercises)
                : nil
            guard mine == insightGeneration, !Task.isCancelled else { return }
            latestWeight = latest
            let snapshot = AnalyticsSnapshot(meals: m, sessions: s, sleep: sl, weighIns: bw, exercises: exercises)
            // Only someone who logs sleep can be short on it.
            var targets = targets
            targets.tracksSleep = targets.tracksSleep || !snapshot.sleep.isEmpty
            insights = RecentInsights.compute(snapshot: snapshot, targets: targets, now: now,
                                              dismissals: dismissals, deepSnapshot: deep,
                                              allowing: areas.allows)
            insightReadiness = RecentInsights.readiness(snapshot: snapshot, targets: targets, now: now)
            energyEstimate = profile.flatMap {
                AdaptiveExpenditure.estimate(meals: m, weighIns: bw, profile: $0, now: now)
            }
        } catch {
            Self.log.error("load insights failed: \(String(describing: error), privacy: .public)")
        }
    }

    /// The analytics input for one range, read fresh and without touching what the
    /// screen shows — the weekly summary (W1) builds on it. nil when a read fails.
    public func snapshot(in range: DateRange, exercises: [Exercise]) async -> AnalyticsSnapshot? {
        do {
            let m = try await mealStore.mealsInRange(start: range.start, end: range.endExclusive)
            let s = try await sessionStore.workoutSessionsInRange(start: range.start, end: range.endExclusive)
            let sl = mergedSleep(
                try await sleepStore.sleepEntriesInRange(start: range.start, end: range.endExclusive),
                range.start, range.endExclusive)
            let bw = mergedWeighIns(
                try await bodyWeightStore.bodyWeightEntriesInRange(start: range.start, end: range.endExclusive),
                range.start, range.endExclusive)
            return AnalyticsSnapshot(meals: m, sessions: s, sleep: sl, weighIns: bw, exercises: exercises)
        } catch {
            Self.log.error("weekly snapshot failed: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    /// The monthly report (I-7, Pro) for the month containing `date`, against the
    /// month before. nil when a read fails.
    public func monthlyReport(
        containing date: Date, targets: GoalTargets, exercises: [Exercise], now: Date = .now
    ) async -> MonthlyReport? {
        let month = MonthlyReport.month(containing: date)
        guard let snapshot = await snapshot(in: MonthlyReport.dataRange(for: month), exercises: exercises) else {
            return nil
        }
        do {
            let all = try await sessionStore.allWorkoutSessions()
            let history = AnalyticsSnapshot(meals: [], sessions: all, sleep: [], weighIns: [], exercises: exercises)
            var targets = targets
            targets.tracksSleep = targets.tracksSleep || !snapshot.sleep.isEmpty
            return MonthlyReport.compute(month: month, snapshot: snapshot, history: history.sessions,
                                         targets: targets, now: now)
        } catch {
            Self.log.error("monthly report failed: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    private func mergedSleep(_ logged: [SleepEntry], _ start: Date, _ end: Date) -> [SleepEntry] {
        let imported = importedSleep.filter { $0.startedAt >= start && $0.startedAt < end }
        return HealthMerge.sleep(logged: logged, imported: imported).sorted { $0.startedAt < $1.startedAt }
    }

    private func mergedWeighIns(_ logged: [BodyWeightEntry], _ start: Date, _ end: Date) -> [BodyWeightEntry] {
        let imported = importedWeighIns.filter { $0.recordedAt >= start && $0.recordedAt <= end }
        return HealthMerge.weighIns(logged: logged, imported: imported).sorted { $0.recordedAt < $1.recordedAt }
    }
}
