import Foundation
import WellnessModels

/// The numbers above the fasting history (Pro, F5): how many fasts ended, how many
/// reached their target, the average and the longest. Pure: the caller passes the
/// sessions and the time. Only finished fasts count; a running one is shown apart.
public struct FastingSummary: Equatable, Sendable {
    /// Finished fasts.
    public var finished: Int
    /// Finished fasts that lasted their full target.
    public var completed: Int
    /// Mean length of finished fasts, hours; nil with none.
    public var averageHours: Double?
    /// Longest finished fast, hours; nil with none.
    public var longestHours: Double?
    /// Days in a row, ending today or yesterday, with a completed fast (by the day
    /// the fast ended). 0 when the last one is older.
    public var streakDays: Int

    public static let empty = FastingSummary(
        finished: 0, completed: 0, averageHours: nil, longestHours: nil, streakDays: 0)

    public static func build(
        _ sessions: [FastingSession], now: Date, calendar: Calendar
    ) -> FastingSummary {
        let done = sessions.filter { !$0.isActive }
        guard !done.isEmpty else { return .empty }
        let hours = done.map { $0.elapsed(at: now) / 3600 }
        let completedSessions = done.filter { $0.reachedTarget(at: now) }
        return FastingSummary(
            finished: done.count,
            completed: completedSessions.count,
            averageHours: hours.reduce(0, +) / Double(hours.count),
            longestHours: hours.max(),
            streakDays: streak(completedSessions, now: now, calendar: calendar))
    }

    private static func streak(_ completed: [FastingSession], now: Date, calendar: Calendar) -> Int {
        let days = Set(completed.compactMap { $0.endedAt.map { calendar.startOfDay(for: $0) } })
        var day = calendar.startOfDay(for: now)
        // A streak still counts until today ends: start from yesterday if today has none yet.
        if !days.contains(day) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day) else { return 0 }
            day = yesterday
        }
        var count = 0
        while days.contains(day) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }
}

/// The history list, newest first, finished fasts only.
public enum FastingHistory {
    public static func finished(_ sessions: [FastingSession]) -> [FastingSession] {
        sessions.filter { !$0.isActive }.sorted { $0.startedAt > $1.startedAt }
    }
}
