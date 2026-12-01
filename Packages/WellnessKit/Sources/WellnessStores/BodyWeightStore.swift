import Foundation
import Observation
import os
import WellnessModels
import WellnessPersistence

/// Body-weight logging (GAP-1): add / edit / delete entries, newest first.
@MainActor @Observable
public final class BodyWeightFeatureStore {
    public static let validRangeKg: ClosedRange<Double> = BodyWeightEntry.validRangeKg

    public private(set) var entries: [BodyWeightEntry] = []
    public private(set) var isLoading = false
    /// True after a failed load/save; the screen shows an alert and resets it (ARC-7).
    public var didFail = false

    private let store: any BodyWeightStore
    private let now: @Sendable () -> Date
    private static let log = Logger(subsystem: "com.matan.wellnessx", category: "bodyweight")

    public init(store: any BodyWeightStore, now: @escaping @Sendable () -> Date = { Date() }) {
        self.store = store
        self.now = now
    }

    public static func isValid(kg: Double) -> Bool {
        kg.isFinite && validRangeKg.contains(kg)
    }

    public var latest: BodyWeightEntry? { entries.first }

    public func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            entries = try await store.recentBodyWeightEntries(limit: 200)
        } catch {
            Self.log.error("load body weight failed: \(String(describing: error), privacy: .public)")
            didFail = true
        }
    }

    /// Returns false (and stores nothing) when `kg` is outside `BodyWeightEntry.validRangeKg`.
    @discardableResult
    public func add(kg: Double, at date: Date? = nil, note: String? = nil) async -> Bool {
        guard Self.isValid(kg: kg) else { return false }
        let entry = BodyWeightEntry(
            id: UUID().uuidString, recordedAt: date ?? now(), kg: kg,
            note: note.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 })
        return await perform("add body weight") { try await self.store.insertBodyWeightEntry(entry) }
    }

    @discardableResult
    public func update(_ entry: BodyWeightEntry) async -> Bool {
        guard Self.isValid(kg: entry.kg) else { return false }
        return await perform("update body weight") { try await self.store.updateBodyWeightEntry(entry) }
    }

    @discardableResult
    public func delete(id: String) async -> Bool {
        await perform("delete body weight") { try await self.store.deleteBodyWeightEntry(id: id) }
    }

    private func perform(_ what: String, _ op: () async throws -> Void) async -> Bool {
        do {
            try await op()
            await load()
            return true
        } catch {
            Self.log.error("\(what, privacy: .public) failed: \(String(describing: error), privacy: .public)")
            didFail = true
            return false
        }
    }
}
