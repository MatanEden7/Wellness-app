import Testing
import Foundation
import WellnessModels
import WellnessServices
import WellnessTestSupport
@testable import WellnessStores

// The app picks up widget-button taps (§25 H6) and writes them into its stores.
@MainActor
@Suite("Widget action inbox")
struct WidgetActionInboxTests {
    @Test("glasses go to the day they were tapped; the queue empties")
    func water() async throws {
        let h = try StoreHarness()
        let queue = WidgetActionQueue(defaults: TestDefaults.make())
        let yesterday = h.clock.now.addingTimeInterval(-86_400)
        queue.append(.addWater(at: h.clock.now))
        queue.append(.addWater(at: h.clock.now))
        queue.append(.addWater(at: yesterday))
        let inbox = WidgetActionInbox(queue: queue, water: h.water, calendar: h.calendar)

        #expect(await inbox.drain() == 3)
        #expect(h.water.glasses == 2)
        #expect(try await h.data.waterDay(on: LocalDate(yesterday))?.glasses == 1)
        #expect(queue.pending().isEmpty)
        #expect(await inbox.drain() == 0)
    }

    @Test("glasses add to what was logged in the app, up to the cap")
    func waterAddsToExisting() async throws {
        let h = try StoreHarness()
        await h.water.addGlass()
        let queue = WidgetActionQueue(defaults: TestDefaults.make())
        queue.append(.addWater(at: h.clock.now))
        await WidgetActionInbox(queue: queue, water: h.water, calendar: h.calendar).drain()
        #expect(h.water.glasses == 2)
    }

    @Test("Mark done completes that day's occurrence only")
    func markDone() async throws {
        let h = try StoreHarness()
        let breakfast = Fixture.event(
            id: "b", title: "Breakfast", type: .meal, scheduledAt: at(2026, 3, 1, 8), recurrence: .daily)
        try await h.calendar.addEvent(breakfast)
        let queue = WidgetActionQueue(defaults: TestDefaults.make())
        let tap = try #require(WidgetAction.markDone(widgetEventId: "b|2026-03-10", at: h.clock.now))
        queue.append(tap)

        #expect(await WidgetActionInbox(queue: queue, water: h.water, calendar: h.calendar).drain() == 1)
        #expect(h.calendar.eventsForDate(at(2026, 3, 10, 8)).first?.status == .completed)
        #expect(h.calendar.eventsForDate(at(2026, 3, 11, 8)).first?.status == .planned)
        #expect(queue.pending().isEmpty)
    }
}
