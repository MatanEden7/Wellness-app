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

    @Test("a failed Mark done stays queued and is written on the next activation")
    func failedMarkDoneIsRetried() async throws {
        let h = try StoreHarness()
        let calendar = h.flakyCalendar()
        try await calendar.addEvent(Fixture.event(id: "e", scheduledAt: at(2026, 3, 10, 13)))
        let queue = WidgetActionQueue(defaults: TestDefaults.make())
        queue.append(try #require(WidgetAction.markDone(widgetEventId: "e|2026-03-10", at: h.clock.now)))
        let inbox = WidgetActionInbox(queue: queue, water: h.water, calendar: calendar)

        h.flaky.failing = true
        #expect(await inbox.drain() == 0)
        #expect(queue.pending().count == 1)

        h.flaky.failing = false
        #expect(await inbox.drain() == 1)
        #expect(queue.pending().isEmpty)
        #expect(calendar.eventsForDate(at(2026, 3, 10, 13)).first?.status == .completed)
    }

    @Test("Mark done for an event deleted since is dropped, not kept forever")
    func deletedEvent() async throws {
        let h = try StoreHarness()
        let queue = WidgetActionQueue(defaults: TestDefaults.make())
        queue.append(try #require(WidgetAction.markDone(widgetEventId: "gone|2026-03-10", at: h.clock.now)))
        #expect(await WidgetActionInbox(queue: queue, water: h.water, calendar: h.calendar).drain() == 1)
        #expect(queue.pending().isEmpty)
    }

    @Test("Health gets each drained glass at the time it was tapped")
    func healthGetsTapTimes() async throws {
        let h = try StoreHarness()
        await h.health.connect()
        let queue = WidgetActionQueue(defaults: TestDefaults.make())
        let first = h.clock.now.addingTimeInterval(-3600), second = h.clock.now.addingTimeInterval(-600)
        queue.append(.addWater(at: second))
        queue.append(.addWater(at: first))
        await WidgetActionInbox(queue: queue, water: h.water, calendar: h.calendar).drain()
        #expect(h.healthSource.savedWater.map(\.date) == [first, second])
    }

    @Test("glasses stop at the daily cap and the extra taps are still cleared")
    func cap() async throws {
        let h = try StoreHarness()
        #expect(await h.water.addGlasses(WaterDay.maxGlasses - 1, on: LocalDate(h.clock.now)))
        let queue = WidgetActionQueue(defaults: TestDefaults.make())
        for _ in 0..<3 { queue.append(.addWater(at: h.clock.now)) }
        #expect(await WidgetActionInbox(queue: queue, water: h.water, calendar: h.calendar).drain() == 3)
        #expect(h.water.glasses == WaterDay.maxGlasses)
        #expect(queue.pending().isEmpty)
    }

    @Test("start fast from the widget: the fast starts at the tap, with the user's preset")
    func startFast() async throws {
        let h = try StoreHarness()
        let queue = WidgetActionQueue(defaults: TestDefaults.make())
        let tapped = h.clock.now.addingTimeInterval(-1800)
        queue.append(WidgetAction(kind: .startFast(targetMinutes: 960), day: LocalDate(tapped), at: tapped))
        let inbox = WidgetActionInbox(queue: queue, water: h.water, calendar: h.calendar, fasting: h.fasting)

        #expect(await inbox.drain() == 1)
        #expect(h.fasting.active?.startedAt == tapped)
        #expect(h.fasting.active?.targetMinutes == h.fasting.preset.targetMinutes(customHours: h.fasting.customHours))
        #expect(queue.pending().isEmpty)
    }

    @Test("start then stop: the fast is saved ended at the stop tap")
    func startThenStop() async throws {
        let h = try StoreHarness()
        let queue = WidgetActionQueue(defaults: TestDefaults.make())
        let start = h.clock.now.addingTimeInterval(-3 * 3600)
        let stop = h.clock.now.addingTimeInterval(-3600)
        queue.append(WidgetAction(kind: .startFast(targetMinutes: 960), day: LocalDate(start), at: start))
        queue.append(WidgetAction(kind: .stopFast, day: LocalDate(stop), at: stop))
        let inbox = WidgetActionInbox(queue: queue, water: h.water, calendar: h.calendar, fasting: h.fasting)

        #expect(await inbox.drain() == 2)
        #expect(h.fasting.active == nil)
        #expect(h.fasting.history.first?.startedAt == start)
        #expect(h.fasting.history.first?.endedAt == stop)
    }

    @Test("a start while a fast runs, or a stop with none, is already true: dropped, nothing changes")
    func redundantFastTaps() async throws {
        let h = try StoreHarness()
        #expect(await h.fasting.start(preset: .sixteenEight))
        let running = try #require(h.fasting.active)
        let queue = WidgetActionQueue(defaults: TestDefaults.make())
        queue.append(WidgetAction(kind: .startFast(targetMinutes: 720), day: LocalDate(h.clock.now), at: h.clock.now))
        let inbox = WidgetActionInbox(queue: queue, water: h.water, calendar: h.calendar, fasting: h.fasting)
        #expect(await inbox.drain() == 1)
        #expect(h.fasting.active == running)

        #expect(await h.fasting.stop())
        queue.append(WidgetAction(kind: .stopFast, day: LocalDate(h.clock.now), at: h.clock.now))
        #expect(await inbox.drain() == 1)
        #expect(h.fasting.history.count == 1)
    }

    @Test("fast taps wait in the queue when the inbox has no fasting store")
    func fastWithoutStore() async throws {
        let h = try StoreHarness()
        let queue = WidgetActionQueue(defaults: TestDefaults.make())
        queue.append(WidgetAction(kind: .stopFast, day: LocalDate(h.clock.now), at: h.clock.now))
        #expect(await WidgetActionInbox(queue: queue, water: h.water, calendar: h.calendar).drain() == 0)
        #expect(queue.pending().count == 1)
    }
}

@Suite("WidgetActionInbox: favourite meals")
@MainActor
struct FavoriteMealInboxTests {
    private func setUp() async throws -> StoreHarness {
        let h = try StoreHarness()
        try await h.data.insertFood(Fixture.food(id: "oats", name: "Oats", unit: "100g", kcal: 380, protein: 13, carbs: 60, fat: 7))
        try await h.meals.insertMealTemplate(Fixture.mealTemplate(
            id: "breakfast", name: "Breakfast", isFavorite: true,
            items: [Fixture.mealTemplateItem(id: "i1", templateId: "breakfast", foodId: "oats", amount: 1)]))
        return h
    }

    private func tap(_ h: StoreHarness, at time: Date) -> WidgetAction {
        WidgetAction(kind: .logMeal(templateId: "breakfast", kcal: 380, protein: 13, carbs: 60, fat: 7),
                     day: LocalDate(time), at: time)
    }

    @Test("a tap becomes a real meal from the template, at the tap's day and time")
    func logs() async throws {
        let h = try await setUp()
        let queue = WidgetActionQueue(defaults: TestDefaults.make())
        let tapped = h.clock.now.addingTimeInterval(-600)
        let action = tap(h, at: tapped)
        queue.append(action)
        let inbox = WidgetActionInbox(queue: queue, water: h.water, calendar: h.calendar, meals: h.meals)
        #expect(await inbox.drain() == 1)
        let meal = try #require(await h.meals.meal(byId: WidgetActionInbox.mealId(for: action)))
        #expect(meal.name == "Breakfast" && meal.loggedAt == tapped && meal.date == LocalDate(tapped).intValue)
        #expect(meal.items.count == 1 && meal.items.allSatisfy { $0.mealId == meal.id })
        #expect(abs(meal.totalKcal - 380) < 0.5)
        #expect(queue.pending().isEmpty)
    }

    @Test("meals logged from a template, by tap or in the app, are linked to it")
    func linked() async throws {
        let h = try await setUp()
        let d = TestDefaults.make()
        h.meals.templateLinks = MealTemplateLinks(defaults: d)
        let queue = WidgetActionQueue(defaults: TestDefaults.make())
        let action = tap(h, at: h.clock.now)
        queue.append(action)
        #expect(await WidgetActionInbox(queue: queue, water: h.water, calendar: h.calendar, meals: h.meals).drain() == 1)
        let inApp = h.meals.mealFromTemplate(try #require(h.meals.mealTemplates.first))
        let ids = MealTemplateLinks(defaults: d).templateIds()
        #expect(ids[WidgetActionInbox.mealId(for: action)] == "breakfast")
        #expect(ids[inApp.id] == "breakfast")
    }

    @Test("replaying the queue never logs the meal twice")
    func idempotent() async throws {
        let h = try await setUp()
        let action = tap(h, at: h.clock.now)
        let first = WidgetActionQueue(defaults: TestDefaults.make())
        first.append(action)
        #expect(await WidgetActionInbox(queue: first, water: h.water, calendar: h.calendar, meals: h.meals).drain() == 1)
        // The same tap again, as after a crash between saving the meal and clearing the queue.
        let replay = WidgetActionQueue(defaults: TestDefaults.make())
        replay.append(action)
        #expect(await WidgetActionInbox(queue: replay, water: h.water, calendar: h.calendar, meals: h.meals).drain() == 1)
        await h.meals.load()
        #expect(h.meals.todayMeals.filter { $0.name == "Breakfast" }.count == 1)
        #expect(replay.pending().isEmpty)
    }

    @Test("a template deleted since the tap is dropped; without a meal store the tap waits")
    func goneOrWaiting() async throws {
        let h = try await setUp()
        let queue = WidgetActionQueue(defaults: TestDefaults.make())
        queue.append(tap(h, at: h.clock.now))
        #expect(await WidgetActionInbox(queue: queue, water: h.water, calendar: h.calendar).drain() == 0)
        #expect(queue.pending().count == 1)
        try await h.meals.deleteMealTemplate(id: "breakfast")
        #expect(await WidgetActionInbox(queue: queue, water: h.water, calendar: h.calendar, meals: h.meals).drain() == 1)
        await h.meals.load()
        #expect(h.meals.todayMeals.isEmpty)
    }
}

@Suite("WidgetActionInbox: Watch taps")
@MainActor
struct WatchTapInboxTests {
    @Test("a Watch glass is written once, however many times it arrives")
    func replayedGlass() async throws {
        let h = try StoreHarness()
        let d = TestDefaults.make()
        var s = WidgetSnapshot(updatedAt: h.clock.now, waterGlasses: 0, waterGoal: 8)
        s.updatedAt = h.clock.now
        WidgetSnapshotStore.save(s, defaults: d)
        let queue = WidgetActionQueue(defaults: d)
        let inbox = WidgetActionInbox(queue: queue, water: h.water, calendar: h.calendar)
        let tap = WatchAction(kind: .addWater, at: h.clock.now)
        let before = h.water.glasses

        #expect(WatchActionReceiver.enqueue(tap, defaults: d, enabled: true))
        #expect(await inbox.drain() == 1)
        #expect(h.water.glasses == before + 1)
        // Delivered again (user info after the message): refused, nothing written.
        #expect(!WatchActionReceiver.enqueue(tap, defaults: d, enabled: true))
        #expect(await inbox.drain() == 0)
        #expect(h.water.glasses == before + 1)
    }
}
