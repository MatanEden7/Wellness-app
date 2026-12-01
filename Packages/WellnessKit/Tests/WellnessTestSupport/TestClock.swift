import Foundation

/// A settable clock. Hand `clock.read` to any store's `now:` parameter, then move
/// time with `advance(by:)` or by assigning `now`. Lock-protected so the `@Sendable`
/// reader can be called from any actor.
public final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date

    public init(_ now: Date) { current = now }

    public var now: Date {
        get { lock.withLock { current } }
        set { lock.withLock { current = newValue } }
    }

    public func advance(by seconds: TimeInterval) {
        lock.withLock { current = current.addingTimeInterval(seconds) }
    }

    /// Pass as a store's `now:` parameter.
    public var read: @Sendable () -> Date {
        { [self] in now }
    }
}
