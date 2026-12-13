import Foundation
import Observation
import os
import WellnessModels
import WellnessDomain
import WellnessServices

/// Apple Health connection: what the iPhone and Apple Watch recorded (today's
/// activity, workouts, sleep, weight), and writing the user's own logs back.
/// Everything stays on the device; when Health is off or refused, the app works
/// exactly as before and this store stays empty.
@MainActor @Observable
public final class HealthFeatureStore {
    /// How far back imports reach — a year, so Analytics' Year range has data.
    public static let historyDays = 365

    public private(set) var isEnabled: Bool
    public private(set) var isConnecting = false
    /// Today's steps, active calories, exercise minutes and heart rate.
    public private(set) var today: HealthDaySummary = .empty
    /// Health workouts (Watch and other apps), newest first. Not merged with the
    /// app's sessions here — `HealthMerge.workouts` does that where they are shown.
    public private(set) var workouts: [HealthWorkout] = []
    /// Health nights as read-only sleep entries (`HealthImport.idPrefix` ids).
    public private(set) var sleep: [SleepEntry] = []
    /// Health weigh-ins as read-only entries.
    public private(set) var weighIns: [BodyWeightEntry] = []
    public var didFail = false

    /// Called after each refresh, so the sleep and analytics stores can merge.
    public var onRefresh: (@MainActor (HealthFeatureStore) -> Void)?

    private let source: (any HealthDataSource)?
    private let prefs: Preferences
    private let now: @Sendable () -> Date
    private static let log = Logger(subsystem: "com.matan.wellnessx", category: "health")

    public init(
        source: (any HealthDataSource)?, prefs: Preferences = Preferences(),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.source = source
        self.prefs = prefs
        self.now = now
        self.isEnabled = prefs.healthEnabled && (source?.isAvailable ?? false)
    }

    public var isAvailable: Bool { source?.isAvailable ?? false }

    /// Asks for permission and turns the connection on. Health never says which
    /// read types were refused, so "connected" means the sheet was answered; a
    /// refused type simply reads as empty.
    @discardableResult
    public func connect() async -> Bool {
        guard let source, source.isAvailable else { return false }
        isConnecting = true
        defer { isConnecting = false }
        do {
            try await source.requestAuthorization()
        } catch {
            Self.log.error("health authorization failed: \(String(describing: error), privacy: .public)")
            didFail = true
            return false
        }
        prefs.healthEnabled = true
        isEnabled = true
        await refresh()
        return true
    }

    /// "Fill from Apple Health" in onboarding (O-3): asks for permission (the
    /// system sheet shows only the first time) and reads sex, birth date, height
    /// and weight. Doesn't turn on the ongoing connection — that stays a choice
    /// in Settings. Nil when Health is unavailable or the request failed.
    public func readBodyProfile() async -> HealthBodyProfile? {
        guard let source, source.isAvailable else { return nil }
        isConnecting = true
        defer { isConnecting = false }
        do {
            try await source.requestAuthorization()
            return try await source.bodyProfile()
        } catch {
            Self.log.error("health body profile failed: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    /// Stops reading and writing. Data already written to Health stays there (the
    /// user manages it in the Health app); imports disappear from the app.
    public func disconnect() {
        prefs.healthEnabled = false
        isEnabled = false
        today = .empty
        workouts = []
        sleep = []
        weighIns = []
        onRefresh?(self)
    }

    public func refresh() async {
        guard isEnabled, let source else { return }
        let end = now()
        let start = Calendar.current.date(byAdding: .day, value: -Self.historyDays, to: end) ?? end
        // Each read on its own: one refused or empty type must not hide the rest.
        if let t = await read("today", { try await source.daySummary(for: end) }) { today = t }
        if let w = await read("workouts", { try await source.workouts(from: start, to: end) }) {
            workouts = w.filter { !$0.isFromThisApp }.sorted { $0.start > $1.start }
        }
        if let s = await read("sleep", { try await source.sleepSamples(from: start, to: end) }) {
            sleep = HealthMerge.nights(from: s).sorted { $0.startedAt > $1.startedAt }
        }
        if let b = await read("weight", { try await source.weightSamples(from: start, to: end) }) {
            weighIns = HealthMerge.weighIns(from: b).sorted { $0.recordedAt > $1.recordedAt }
        }
        onRefresh?(self)
    }

    // MARK: - Writes (the user's own logs)

    /// A finished session, as a strength workout in Fitness and Health.
    public func record(session: WorkoutSession) async {
        guard isEnabled, let source, let end = session.endedAt else { return }
        await write("workout") { try await source.saveWorkout(start: session.startedAt, end: end) }
    }

    public func record(weightKg kg: Double, at date: Date) async {
        guard isEnabled, let source else { return }
        await write("weight") { try await source.saveWeight(kg: kg, at: date) }
    }

    /// A finished night (not an imported one).
    public func record(sleep entry: SleepEntry) async {
        guard isEnabled, let source, !entry.isImported, let end = entry.endedAt else { return }
        await write("sleep") { try await source.saveSleep(start: entry.startedAt, end: end) }
    }

    /// One glass of water (W3).
    public func record(waterMl ml: Int, at date: Date) async {
        guard isEnabled, let source, ml > 0 else { return }
        await write("water") { try await source.saveWater(ml: Double(ml), at: date) }
    }

    /// A −1 glass: takes back the newest water this app wrote that day.
    public func removeLatestWater(on day: LocalDate) async {
        guard isEnabled, let source else { return }
        let start = day.startOfDay()
        let end = day.adding(days: 1).startOfDay()
        await write("water removal") { try await source.removeLatestWater(from: start, to: end) }
    }

    /// Asks again for permission so a newly added type (dietary water) joins the
    /// sheet; Health shows it only for types not asked before. No-op when off.
    public func requestNewTypes() async {
        guard isEnabled, let source else { return }
        await write("authorization") { try await source.requestAuthorization() }
    }

    // MARK: -

    private func read<T>(_ what: String, _ op: () async throws -> T) async -> T? {
        do { return try await op() } catch {
            Self.log.error("health read \(what, privacy: .public) failed: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    /// A failed write is logged, never shown: the log is safe in the app either way.
    private func write(_ what: String, _ op: () async throws -> Void) async {
        do { try await op() } catch {
            Self.log.error("health write \(what, privacy: .public) failed: \(String(describing: error), privacy: .public)")
        }
    }
}
