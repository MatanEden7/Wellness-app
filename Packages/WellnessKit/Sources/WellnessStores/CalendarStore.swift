import Foundation
import Observation
import WellnessModels
import WellnessPersistence

@MainActor @Observable
public final class CalendarFeatureStore {
    public private(set) var events: [ScheduledEvent] = []
    public private(set) var isLoading = false

    private let store: any ScheduledEventStore

    public init(store: any ScheduledEventStore) {
        self.store = store
    }

    public func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            events = try await store.allScheduledEvents()
        } catch {}
    }

    public func eventsForDate(_ date: Date) -> [ScheduledEvent] {
        let cal = Calendar.current
        return events.filter { event in
            if cal.isDate(event.scheduledAt, inSameDayAs: date) { return true }
            guard date >= cal.startOfDay(for: event.scheduledAt) else { return false }
            if let end = event.recurrenceEndDate, date > end { return false }
            switch event.recurrenceType {
            case .none:
                return false
            case .daily:
                return true
            case .weekly:
                let targetWeekday = cal.component(.weekday, from: date) - 1
                if event.recurrenceDays.isEmpty {
                    let eventWeekday = cal.component(.weekday, from: event.scheduledAt) - 1
                    return targetWeekday == eventWeekday
                }
                return event.recurrenceDays.contains(targetWeekday)
            case .monthly:
                return cal.component(.day, from: date) == cal.component(.day, from: event.scheduledAt)
            case .custom:
                guard let interval = event.customInterval, interval > 0 else { return false }
                let days = cal.dateComponents([.day], from: cal.startOfDay(for: event.scheduledAt), to: cal.startOfDay(for: date)).day ?? 0
                return days >= 0 && days % interval == 0
            }
        }
    }

    public func addEvent(_ event: ScheduledEvent) async throws {
        try await store.insertScheduledEvent(event)
        await load()
    }

    public func updateEvent(_ event: ScheduledEvent) async throws {
        try await store.updateScheduledEvent(event)
        await load()
    }

    public func deleteEvent(id: String) async throws {
        try await store.deleteScheduledEvent(id: id)
        await load()
    }

    public func completeEvent(_ id: String) async throws {
        guard var event = try await store.scheduledEvent(byId: id) else { return }
        event.completedAt = .now
        event.status = .completed
        try await store.updateScheduledEvent(event)
        await load()
    }
}
