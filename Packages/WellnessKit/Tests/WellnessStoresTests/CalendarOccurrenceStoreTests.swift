import Testing
import Foundation
import WellnessModels
@testable import WellnessPersistence
@testable import WellnessStores

private let cal = Calendar.wellnessGregorian

private func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 8) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
}

@Suite("Calendar per-occurrence state")
struct CalendarOccurrenceStoreTests {
    @MainActor
    private func makeStore() -> CalendarFeatureStore {
        CalendarFeatureStore(
            store: InMemoryScheduledEventStore(),
            occurrenceStore: InMemoryEventOccurrenceStore(),
            language: { .english }
        )
    }

    private let daily = ScheduledEvent(
        id: "b", title: "Breakfast", type: .meal, scheduledAt: at(2026, 3, 1), recurrenceType: .daily
    )

    @Test("CAL-2: completing one day's occurrence leaves every other day planned")
    @MainActor func completingOneOccurrence() async throws {
        let store = makeStore()
        try await store.addEvent(daily)
        try await store.completeEvent("b", on: at(2026, 3, 3))

        #expect(store.eventsForDate(at(2026, 3, 3)).first?.status == .completed)
        #expect(store.eventsForDate(at(2026, 3, 2)).first?.status == .planned)
        #expect(store.eventsForDate(at(2026, 3, 4)).first?.status == .planned)
        #expect(store.events.first?.status == .planned)   // the series row is never touched
    }

    @Test @MainActor func reopenUndoesCompletion() async throws {
        let store = makeStore()
        try await store.addEvent(daily)
        try await store.completeEvent("b", on: at(2026, 3, 3))
        try await store.reopenEvent("b", on: at(2026, 3, 3))
        #expect(store.eventsForDate(at(2026, 3, 3)).first?.status == .planned)
    }

    @Test("a linked log makes the occurrence done without a separate flag (ARC-3)")
    @MainActor func linkedLogDerivesCompletion() async throws {
        let store = makeStore()
        try await store.addEvent(daily)
        try await store.linkLog(eventId: "b", on: at(2026, 3, 3), logId: "meal-1")
        #expect(store.eventsForDate(at(2026, 3, 3)).first?.status == .completed)
        try await store.unlinkLog(eventId: "b", on: at(2026, 3, 3))
        #expect(store.eventsForDate(at(2026, 3, 3)).first?.status == .planned)
    }

    @Test("a one-off event completes on its own row")
    @MainActor func oneOffCompletes() async throws {
        let store = makeStore()
        try await store.addEvent(ScheduledEvent(id: "o", title: "Once", type: .workout, scheduledAt: at(2026, 3, 2)))
        try await store.completeEvent("o", on: at(2026, 3, 2))
        #expect(store.events.first?.status == .completed)
        #expect(store.eventsForDate(at(2026, 3, 2)).first?.status == .completed)
    }

    @Test("CAL-3: deleting one occurrence keeps the series; deleting the series removes it")
    @MainActor func deleteScopes() async throws {
        let store = makeStore()
        try await store.addEvent(daily)
        try await store.deleteEvent(id: "b", scope: .occurrence, on: at(2026, 3, 3))
        #expect(store.eventsForDate(at(2026, 3, 3)).isEmpty)
        #expect(store.eventsForDate(at(2026, 3, 4)).count == 1)
        #expect(store.events.count == 1)

        try await store.deleteEvent(id: "b", scope: .series)
        #expect(store.events.isEmpty)
        #expect(store.eventsForDate(at(2026, 3, 4)).isEmpty)
    }

    @Test("CAL-4: two events sharing a type and title on one day are both shown")
    @MainActor func sameTitleNotCollapsed() async throws {
        let store = makeStore()
        try await store.addEvent(ScheduledEvent(id: "g1", title: "Gym", type: .workout, scheduledAt: at(2026, 3, 2, 7)))
        try await store.addEvent(ScheduledEvent(id: "g2", title: "Gym", type: .workout, scheduledAt: at(2026, 3, 2, 18)))
        let day = store.eventsForDate(at(2026, 3, 2))
        #expect(day.map(\.id) == ["g1", "g2"])   // both, in time order
    }

    @Test("a generated Sunday workout shows on Sundays (CAL-1, end to end)")
    @MainActor func weeklyOnTheRightDay() async throws {
        let store = makeStore()
        try await store.addEvent(ScheduledEvent(
            id: "w", title: "Push", type: .workout, scheduledAt: at(2026, 3, 1, 7),
            recurrenceType: .weekly, recurrenceDays: [1]
        ))
        #expect(store.eventsForDate(at(2026, 3, 8)).count == 1)
        #expect(store.eventsForDate(at(2026, 3, 9)).isEmpty)
    }

    @Test("PERF-3: the month map agrees with per-day lookup and clamps Jan 31")
    @MainActor func monthMap() async throws {
        let store = makeStore()
        try await store.addEvent(ScheduledEvent(id: "m", title: "Bill", type: .meal, scheduledAt: at(2026, 1, 31),
                                                recurrenceType: .monthly))
        try await store.addEvent(daily)
        let map = store.monthMap(for: at(2026, 2, 10))
        #expect(map.count == 28)
        for (d, events) in map {
            #expect(events.map(\.id) == store.eventsForDate(d.startOfDay()).map(\.id))
        }
        #expect(map[LocalDate(year: 2026, month: 2, day: 28)]?.contains { $0.id == "m" } == true)
        #expect(map[LocalDate(year: 2026, month: 2, day: 27)]?.contains { $0.id == "m" } == false)
    }
}
