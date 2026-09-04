import Foundation

/// A local change waiting to be pushed.
public struct OutboxEntry: Sendable, Hashable, Codable {
    public let key: RecordKey
    public var record: SyncRecord
    public var attempts: Int
    public var nextAttemptAt: Date
    public var lastError: String?

    public init(record: SyncRecord, attempts: Int = 0, nextAttemptAt: Date = .distantPast) {
        self.key = record.key
        self.record = record
        self.attempts = attempts
        self.nextAttemptAt = nextAttemptAt
    }
}

/// Pending local writes, in order, surviving process death.
///
/// Keyed by record so a row edited five times offline pushes once with its
/// final state rather than five times — the server only needs the destination,
/// and replaying intermediate states would produce spurious conflict notes on
/// the other device.
public struct Outbox: Sendable, Codable {
    private(set) var entries: [RecordKey: OutboxEntry]
    /// Insertion order, so dependency ordering has something stable to sort.
    private(set) var order: [RecordKey]

    public init() {
        entries = [:]
        order = []
    }

    public var count: Int { entries.count }
    public var isEmpty: Bool { entries.isEmpty }

    /// Records a local write. Re-recording the same row replaces its payload and
    /// keeps its original queue position.
    public mutating func enqueue(_ record: SyncRecord) {
        if entries[record.key] != nil {
            entries[record.key]!.record = record
            // Retry state resets: this is new content, not the old failure.
            entries[record.key]!.attempts = 0
            entries[record.key]!.nextAttemptAt = .distantPast
            entries[record.key]!.lastError = nil
        } else {
            entries[record.key] = OutboxEntry(record: record)
            order.append(record.key)
        }
    }

    /// Entries due for a push attempt, parents before children.
    public func due(at now: Date = .now, limit: Int = 200) -> [OutboxEntry] {
        let ready = order.compactMap { entries[$0] }
            .filter { $0.nextAttemptAt <= now }
        let ordered = SyncDependencyOrder.applyOrder(ready.map(\.record))
        var byKey: [RecordKey: OutboxEntry] = [:]
        for e in ready { byKey[e.key] = e }
        return ordered.prefix(limit).compactMap { byKey[$0.key] }
    }

    /// Confirms a push. Removing by key means a row edited *again* while the
    /// push was in flight is not dropped — its newer payload is a different
    /// entry state and stays queued.
    public mutating func acknowledge(_ key: RecordKey, serverSeq: Int, pushedUpdatedAt: Date) {
        guard let entry = entries[key] else { return }
        // Only clear it if what we pushed is still what is queued.
        guard entry.record.updatedAt <= pushedUpdatedAt else { return }
        entries.removeValue(forKey: key)
        order.removeAll { $0 == key }
    }

    /// Records a failure and backs off: 2s, 4s, 8s … capped at 5 minutes.
    public mutating func fail(_ key: RecordKey, error: String, now: Date = .now) {
        guard var entry = entries[key] else { return }
        entry.attempts += 1
        entry.lastError = error
        let delay = Swift.min(pow(2.0, Double(entry.attempts)), 300)
        entry.nextAttemptAt = now.addingTimeInterval(delay)
        entries[key] = entry
    }

    // MARK: - Durability

    public func serialized() throws -> Data {
        try JSONEncoder().encode(self)
    }

    public static func restored(from data: Data) throws -> Outbox {
        try JSONDecoder().decode(Outbox.self, from: data)
    }
}
