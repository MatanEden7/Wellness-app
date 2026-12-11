import Foundation
import Observation
import os
import WellnessModels
import WellnessPersistence
import WellnessDomain

@MainActor @Observable
public final class SleepFeatureStore {
    public private(set) var recentEntries: [SleepEntry] = []
    public private(set) var activeSleep: SleepEntry?
    public private(set) var isLoading = false
    /// Nights read from Apple Health (`HealthFeatureStore`); read-only.
    public var importedNights: [SleepEntry] = []
    /// A night was finished or logged here — for writing it to Apple Health.
    public var onNightLogged: (@MainActor (SleepEntry) -> Void)?
    /// True after a failed load/save; the screen shows an alert and resets it (ARC-7).
    public var didFail = false

    private let store: any SleepStore
    private let now: @Sendable () -> Date
    private static let log = Logger(subsystem: "com.matan.wellnessx", category: "sleep")

    public init(store: any SleepStore, now: @escaping @Sendable () -> Date = { Date() }) {
        self.store = store
        self.now = now
    }

    public func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            recentEntries = try await store.recentSleepEntries(limit: 30)
            activeSleep = recentEntries.first { $0.endedAt == nil }
        } catch {
            Self.log.error("load sleep failed: \(String(describing: error), privacy: .public)")
            didFail = true
        }
    }

    public func startSleep() async throws -> SleepEntry {
        let entry = SleepEntry(id: UUID().uuidString, startedAt: now())
        try await store.insertSleepEntry(entry)
        activeSleep = entry
        await load()
        return entry
    }

    public func stopSleep(_ id: String) async throws {
        guard var entry = try await store.sleepEntry(byId: id) else { return }
        entry.endedAt = now()
        try await store.updateSleepEntry(entry)
        activeSleep = nil
        await load()
        onNightLogged?(entry)
    }

    public func updateSleep(_ entry: SleepEntry) async throws {
        try await store.updateSleepEntry(entry)
        await load()
    }

    public func insertSleep(_ entry: SleepEntry) async throws {
        try await store.insertSleepEntry(entry)
        await load()
        onNightLogged?(entry)
    }

    /// Logged nights plus Health nights that don't overlap one, newest first.
    /// Completed only — the running timer is `activeSleep`.
    public var nights: [SleepEntry] {
        HealthMerge.sleep(logged: recentEntries, imported: importedNights).filter { $0.endedAt != nil }
    }

    public func deleteSleep(id: String) async throws {
        try await store.deleteSleepEntry(id: id)
        await load()
    }

    public func sleep(byId id: String) async -> SleepEntry? {
        try? await store.sleepEntry(byId: id)
    }

    public var lastNightHours: Double? {
        nights.first?.durationInHours
    }

    public var weekAvgHours: Double? {
        let completed = nights.prefix(7)
        guard !completed.isEmpty else { return nil }
        let total = completed.compactMap(\.durationInHours).reduce(0, +)
        return total / Double(completed.count)
    }

    /// Completed nights that started within the 7 days before `now` (GAP-6 week mode).
    public var weekNights: [SleepEntry] {
        let cutoff = now().addingTimeInterval(-7 * 86_400)
        return nights.filter { $0.startedAt >= cutoff }
    }
    public var weekTotalHours: Double {
        weekNights.compactMap(\.durationInHours).reduce(0, +)
    }
    public var weekNightAverageHours: Double? {
        weekNights.isEmpty ? nil : weekTotalHours / Double(weekNights.count)
    }

    public func entriesInRange(start: Date, end: Date) async -> [SleepEntry] {
        do {
            let logged = try await store.sleepEntriesInRange(start: start, end: end)
            let imported = importedNights.filter { $0.startedAt >= start && $0.startedAt < end }
            return HealthMerge.sleep(logged: logged, imported: imported)
        } catch {
            Self.log.error("load sleep range failed: \(String(describing: error), privacy: .public)")
            didFail = true
            return []
        }
    }
}
