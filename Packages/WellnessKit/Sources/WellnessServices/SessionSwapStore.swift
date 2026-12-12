import Foundation

/// W-3: the exercises swapped in a workout session for that session only
/// (`originalExerciseId -> replacementExerciseId`), kept on the device so a
/// resumed session shows the same exercises. No schema change: the session's
/// logged sets already carry the replacement's id; this only remembers which
/// plan row it stands in for. Only the most recent sessions are kept.
public struct SessionSwapStore: @unchecked Sendable {
    static let key = "session_exercise_swaps"
    static let keptSessions = 20

    private struct Entry: Codable {
        var sessionId: String
        var swaps: [String: String]
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func swaps(forSession sessionId: String) -> [String: String] {
        load().first { $0.sessionId == sessionId }?.swaps ?? [:]
    }

    /// Records that `replacementId` stands in for `originalId` in this session. A
    /// swap of a swap keeps pointing at the plan's own exercise; swapping back to
    /// the original forgets the swap.
    public func record(sessionId: String, originalId: String, replacementId: String) {
        var entries = load()
        var entry = entries.first { $0.sessionId == sessionId } ?? Entry(sessionId: sessionId, swaps: [:])
        entries.removeAll { $0.sessionId == sessionId }
        let planId = entry.swaps.first { $0.value == originalId }?.key ?? originalId
        if planId == replacementId {
            entry.swaps[planId] = nil
        } else {
            entry.swaps[planId] = replacementId
        }
        if !entry.swaps.isEmpty { entries.append(entry) }
        save(Array(entries.suffix(Self.keptSessions)))
    }

    private func load() -> [Entry] {
        guard let data = defaults.data(forKey: Self.key),
              let decoded = try? JSONDecoder().decode([Entry].self, from: data) else { return [] }
        return decoded
    }

    private func save(_ entries: [Entry]) {
        if let data = try? JSONEncoder().encode(entries) {
            defaults.set(data, forKey: Self.key)
        }
    }
}
