import Foundation

public struct ScheduledEvent: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var description: String?
    public var type: EventType
    public var scheduledAt: Date
    public var completedAt: Date?
    public var status: EventStatus
    public var recurrenceType: RecurrenceType
    public var recurrenceDays: [Int]
    public var customInterval: Int?
    public var recurrenceEndDate: Date?
    public var templateId: String?
    public init(
        id: String,
        title: String,
        description: String? = nil,
        type: EventType,
        scheduledAt: Date,
        completedAt: Date? = nil,
        status: EventStatus = .planned,
        recurrenceType: RecurrenceType = .none,
        recurrenceDays: [Int] = [],
        customInterval: Int? = nil,
        recurrenceEndDate: Date? = nil,
        templateId: String? = nil
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.type = type
        self.scheduledAt = scheduledAt
        self.completedAt = completedAt
        self.status = status
        self.recurrenceType = recurrenceType
        self.recurrenceDays = recurrenceDays
        self.customInterval = customInterval
        self.recurrenceEndDate = recurrenceEndDate
        self.templateId = templateId
    }
}

/// Whether deleting a recurring event removes just the tapped day or the
/// whole series (CAL-3).
public enum EventDeleteScope: Sendable {
    case occurrence
    case series
}

public enum OccurrenceStatus: String, Codable, Sendable {
    case completed, skipped
}

/// State of ONE occurrence of an event, as its own record keyed by
/// (eventId, LocalDate) — not a list on the event row (FIX-2 / SYN-A): two
/// devices completing different days write two different records, so neither
/// completion is lost to whole-row last-writer-wins.
///
/// `linkedLogId` is the meal / workout session / sleep entry logged against this
/// occurrence. Where it exists, "done" is derived from the link (ARC-3), not
/// from an independent flag.
public struct EventOccurrence: Codable, Hashable, Sendable, Identifiable {
    public var eventId: String
    public var date: LocalDate
    public var status: OccurrenceStatus
    public var linkedLogId: String?

    public init(eventId: String, date: LocalDate, status: OccurrenceStatus, linkedLogId: String? = nil) {
        self.eventId = eventId; self.date = date; self.status = status; self.linkedLogId = linkedLogId
    }

    public var id: String { Self.key(eventId: eventId, date: date) }

    public static func key(eventId: String, date: LocalDate) -> String {
        "\(eventId)|\(date)"
    }

    /// Completed either explicitly or because a log is linked to it.
    public var isCompleted: Bool {
        status == .completed || (status != .skipped && linkedLogId != nil)
    }
}

/// Matches a `ScheduledEvent`'s recurrence rule against calendar days. Shared by
/// `CalendarFeatureStore` and `NotificationCoordinator` so they never disagree
/// about which days an event lands on (CAL-1: the generator emits Calendar-native
/// weekdays 1-7, 1 = Sunday; the store used to compare against `weekday - 1`).
/// All math uses `Calendar.wellnessGregorian` (Sunday-first) unless told otherwise.
public enum RecurrenceMatcher {
    public static func occurs(
        _ event: ScheduledEvent,
        on date: Date,
        calendar: Calendar = .wellnessGregorian
    ) -> Bool {
        occurs(event, on: LocalDate(date, calendar: calendar), calendar: calendar)
    }

    public static func occurs(
        _ event: ScheduledEvent,
        on day: LocalDate,
        calendar cal: Calendar = .wellnessGregorian
    ) -> Bool {
        let start = LocalDate(event.scheduledAt, calendar: cal)
        if day == start { return true }
        guard day > start else { return false }
        if let end = event.recurrenceEndDate, day > LocalDate(end, calendar: cal) { return false }
        switch event.recurrenceType {
        case .none:
            return false
        case .daily:
            return true
        case .weekly:
            let target = day.weekday(calendar: cal)
            if event.recurrenceDays.isEmpty { return target == start.weekday(calendar: cal) }
            return event.recurrenceDays.contains(target)
        case .monthly:
            return matchesMonthlyDay(baseDay: start.day, candidate: day, cal: cal)
        case .custom:
            guard let interval = event.customInterval, interval > 0 else { return false }
            let days = cal.dateComponents(
                [.day], from: start.startOfDay(calendar: cal), to: day.startOfDay(calendar: cal)
            ).day ?? 0
            return days >= 0 && days % interval == 0
        }
    }

    /// Matches the day-of-month, clamped to the target month's last day, so a
    /// Jan 31 monthly event still lands in February/April/June (CAL-7).
    public static func matchesMonthlyDay(baseDay: Int, candidate: LocalDate, cal: Calendar = .wellnessGregorian) -> Bool {
        if candidate.day == baseDay { return true }
        guard let range = cal.range(of: .day, in: .month, for: candidate.startOfDay(calendar: cal)) else { return false }
        let last = range.upperBound - 1
        return candidate.day == last && baseDay > last
    }

    /// The time-of-day of the series applied to `day`.
    public static func startDate(
        of event: ScheduledEvent, on day: LocalDate, calendar cal: Calendar = .wellnessGregorian
    ) -> Date? {
        let t = cal.dateComponents([.hour, .minute, .second], from: event.scheduledAt)
        var c = DateComponents(year: day.year, month: day.month, day: day.day)
        c.hour = t.hour; c.minute = t.minute; c.second = t.second
        return cal.date(from: c)
    }
}
