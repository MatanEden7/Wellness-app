import Foundation

/// A rest countdown defined by an absolute end date rather than a tick counter, so
/// it stays correct across tab switches, backgrounding and view re-creation (WO-3).
/// Pure value type: every query takes `now`, nothing reads the clock.
public struct RestTimer: Equatable, Sendable {
    public private(set) var endDate: Date
    public private(set) var totalSeconds: Int

    public static let adjustStepSeconds = 15

    public init(startingAt now: Date, seconds: Int) {
        let s = max(seconds, 0)
        self.totalSeconds = s
        self.endDate = now.addingTimeInterval(TimeInterval(s))
    }

    /// Whole seconds left, rounded up so the display reads 0 only once finished.
    public func remainingSeconds(at now: Date) -> Int {
        max(Int(endDate.timeIntervalSince(now).rounded(.up)), 0)
    }

    public func isFinished(at now: Date) -> Bool {
        now >= endDate
    }

    /// 0…1 elapsed fraction of the (possibly extended) total.
    public func progress(at now: Date) -> Double {
        guard totalSeconds > 0 else { return 1 }
        let done = 1 - Double(remainingSeconds(at: now)) / Double(totalSeconds)
        return min(max(done, 0), 1)
    }

    /// Adds or removes time. Elapsed time is preserved, so the total (and progress
    /// bar) stretches or shrinks with the remaining time; it never goes below zero.
    public mutating func adjust(by seconds: Int, at now: Date) {
        let remaining = remainingSeconds(at: now)
        let elapsed = max(totalSeconds - remaining, 0)
        let newRemaining = max(remaining + seconds, 0)
        endDate = now.addingTimeInterval(TimeInterval(newRemaining))
        totalSeconds = elapsed + newRemaining
    }
}
