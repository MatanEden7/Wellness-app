import Foundation
import WellnessModels

/// Something the user actually logged — a meal, a workout session or a night of
/// sleep — as the calendar shows it next to the plan (CAL-20).
public struct CalendarLog: Identifiable, Hashable, Sendable {
    public let id: String
    public let kind: EventType
    /// The meal's name; nil for a session or night (the UI names it by kind, or
    /// by the planned event it belongs to).
    public let title: String?
    public let at: Date
    public let day: LocalDate
    /// The planned event this log was made from, if any.
    public let sourceEventId: String?
    /// Meal energy, rounded once.
    public let kcal: Int?
    /// Session or night length.
    public let minutes: Int?

    public init(id: String, kind: EventType, title: String?, at: Date, day: LocalDate,
                sourceEventId: String?, kcal: Int? = nil, minutes: Int? = nil) {
        self.id = id; self.kind = kind; self.title = title; self.at = at; self.day = day
        self.sourceEventId = sourceEventId; self.kcal = kcal; self.minutes = minutes
    }
}

public enum CalendarHistory {
    /// Every log, keyed by its day: a meal by its own date, a session or a night by
    /// the day it started (a night belongs to the evening it began, like the plan's
    /// bedtime event). Unfinished sessions and nights are left out.
    public static func logs(
        meals: [Meal], sessions: [WorkoutSession], sleep: [SleepEntry],
        calendar cal: Calendar = .wellnessGregorian
    ) -> [LocalDate: [CalendarLog]] {
        var out: [CalendarLog] = []
        for m in meals {
            let day = LocalDate(year: m.date / 10_000, month: (m.date / 100) % 100, day: m.date % 100)
            out.append(CalendarLog(
                id: m.id, kind: .meal, title: m.name, at: m.loggedAt ?? m.createdAt, day: day,
                sourceEventId: m.sourceEventId,
                kcal: FoodNutritionMath.roundedInt(m.items.reduce(0) { $0 + $1.kcal })))
        }
        for s in sessions {
            guard let end = s.endedAt else { continue }
            out.append(CalendarLog(
                id: s.id, kind: .workout, title: nil, at: s.startedAt, day: LocalDate(s.startedAt, calendar: cal),
                sourceEventId: s.sourceEventId, minutes: Int(end.timeIntervalSince(s.startedAt) / 60)))
        }
        for n in sleep {
            guard let end = n.endedAt else { continue }
            out.append(CalendarLog(
                id: n.id, kind: .sleep, title: nil, at: n.startedAt, day: LocalDate(n.startedAt, calendar: cal),
                sourceEventId: n.sourceEventId, minutes: Int(end.timeIntervalSince(n.startedAt) / 60)))
        }
        return Dictionary(grouping: out, by: \.day).mapValues { $0.sorted { ($0.at, $0.id) < ($1.at, $1.id) } }
    }

    /// The logs of a day that no planned event already stands for: a log linked to
    /// an occurrence shown that day (by the occurrence's `linkedLogId` or the log's
    /// `sourceEventId`) is shown as that event, done, not a second time.
    public static func unplanned(
        _ logs: [CalendarLog], shownEventIds: Set<String>, linkedLogIds: Set<String>
    ) -> [CalendarLog] {
        logs.filter { log in
            if linkedLogIds.contains(log.id) { return false }
            if let source = log.sourceEventId, shownEventIds.contains(source) { return false }
            return true
        }
    }
}
