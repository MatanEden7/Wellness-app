import Foundation

/// A local change waiting to be pushed.
public struct OutboxEntry: Sendable, Hashable, Codable {
    public let key: RecordKey
    public var record: SyncRecord
    public var attempts: Int
    public var nextAttemptAt: Date
    public var lastError: String?
    /// Bumped on every enqueue of this key. A counter, not a timestamp: a
    /// backward clock step must never make a newer edit look older than what
    /// was pushed (SYNC-5).
    public var generation: Int

    public init(
        record: SyncRecord, attempts: Int = 0, nextAttemptAt: Date = .distantPast,
        generation: Int = 0
    ) {
        self.key = record.key
        self.record = record
        self.attempts = attempts
        self.nextAttemptAt = nextAttemptAt
        self.generation = generation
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
    /// Monotonic within this outbox, independent of wall-clock time.
    private var nextGeneration: Int = 0

    public init() {
        entries = [:]
        order = []
    }

    public var count: Int { entries.count }
    public var isEmpty: Bool { entries.isEmpty }

    /// Records a local write. Re-recording the same row replaces its payload and
    /// keeps its original queue position.
    public mutating func enqueue(_ record: SyncRecord) {
        nextGeneration += 1
        if entries[record.key] != nil {
            entries[record.key]!.record = record
            // Retry state resets: this is new content, not the old failure.
            entries[record.key]!.attempts = 0
            entries[record.key]!.nextAttemptAt = .distantPast
            entries[record.key]!.lastError = nil
            entries[record.key]!.generation = nextGeneration
        } else {
            entries[record.key] = OutboxEntry(record: record, generation: nextGeneration)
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

    /// Confirms a push of the generation that was actually sent (read it from
    /// the entry `due()` returned). A row edited *again* while the push was in
    /// flight carries a higher generation and stays queued — even across a
    /// backward clock step.
    public mutating func acknowledge(_ key: RecordKey, serverSeq: Int, pushedGeneration: Int) {
        guard let entry = entries[key] else { return }
        guard entry.generation <= pushedGeneration else { return }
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
