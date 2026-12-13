import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessServices

// Custom Home on the widgets (§25 H5–H6): the flag / Pro gate, the queue of widget
// taps, the buttons a widget shows, the intents' logic, and the stat selection.

private let now = at(2026, 9, 30, 12, 0)

private func event(_ id: String, _ when: Date, type: String = "meal") -> WidgetEvent {
    WidgetEvent(id: "\(id)|\(LocalDate(when))", title: id, type: type, scheduledAt: when)
}

private func snapshot(
    water: Int? = 3, waterGoal: Int? = 8, hidden: [AppArea] = [], events: [WidgetEvent] = []
) -> WidgetSnapshot {
    WidgetSnapshot(
        todayKcal: 1234.4, kcalGoal: 2000, todayProtein: 80, proteinGoal: 150,
        todayCarbs: 140, todayFat: 50, workoutStreak: 3, nextEvents: events,
        weekAdherence: [
            WidgetDayStatus(dayOfWeek: 1, mealsLogged: true, workoutDone: true),
            WidgetDayStatus(dayOfWeek: 2, mealsLogged: true, sleepLogged: true),
            WidgetDayStatus(dayOfWeek: 3, workoutDone: true),
        ],
        updatedAt: now, waterGlasses: water, waterGoal: waterGoal,
        hiddenAreas: hidden.isEmpty ? nil : hidden.map(\.rawValue))
}

@Suite("Widget Custom Home gate")
struct WidgetFeatureGateTests {
    @Test func theShippedFlagsKeepBothPartsOff() {
        #expect(ReleaseScope.proCustomHome == false)
        #expect(ReleaseScope.showsHomeEditor == false)
        #expect(!WidgetFeatureGate.interactiveButtons())
        #expect(!WidgetFeatureGate.customHome(unlocked: [WidgetFeatureGate.customHomeFeatureId]))
    }

    @Test func flagOffIsAlwaysOff() {
        #expect(!WidgetFeatureGate.customHome(flag: false, subscriptionEnabled: false, unlocked: nil))
        #expect(!WidgetFeatureGate.customHome(flag: false, subscriptionEnabled: true, unlocked: ["customHome"]))
    }

    @Test func withoutTheSubscriptionTheFlagAloneDecides() {
        #expect(WidgetFeatureGate.customHome(flag: true, subscriptionEnabled: false, unlocked: nil))
        #expect(WidgetFeatureGate.customHome(flag: true, subscriptionEnabled: false, unlocked: []))
    }

    @Test func withTheSubscriptionItFollowsWhatTheAppShared() {
        #expect(WidgetFeatureGate.customHome(flag: true, subscriptionEnabled: true, unlocked: ["customHome", "fasting"]))
        #expect(!WidgetFeatureGate.customHome(flag: true, subscriptionEnabled: true, unlocked: ["fasting"]))
        // The app never ran since install: locked, not open.
        #expect(!WidgetFeatureGate.customHome(flag: true, subscriptionEnabled: true, unlocked: nil))
    }

    @Test func theInteractiveButtonsFollowTheirFlag() {
        #expect(WidgetFeatureGate.interactiveButtons(flag: true))
        #expect(!WidgetFeatureGate.interactiveButtons(flag: false))
    }

    @Test func theAppSharesTheResolvedProStateOnlyWhenItChanges() {
        let d = TestDefaults.make()
        #expect(WidgetProState.load(defaults: d) == nil)
        let features = ProFeatures(enabled: [.fasting, .measurements], locked: [.deepInsights])
        #expect(WidgetProState.save(features, defaults: d))
        #expect(WidgetProState.load(defaults: d) == ["fasting", "measurements"])   // locked is not unlocked
        #expect(!WidgetProState.save(features, defaults: d))
        #expect(WidgetProState.save(ProFeatures(enabled: []), defaults: d))
        #expect(WidgetProState.load(defaults: d) == [])
        WidgetProState.clear(defaults: d)
        #expect(WidgetProState.load(defaults: d) == nil)
    }
}

@Suite("Widget action queue")
struct WidgetActionQueueTests {
    @Test func eventKeysRoundTripAndRejectJunk() throws {
        let key = try #require(WidgetEventKey("ev|with|bars|2026-09-30"))
        #expect(key.eventId == "ev|with|bars" && key.day == LocalDate(year: 2026, month: 9, day: 30))
        #expect(key.widgetEventId == "ev|with|bars|2026-09-30")
        for junk in ["", "no-bar", "|2026-09-30", "e|2026-13-01", "e|2026-09", "e|soon"] {
            #expect(WidgetEventKey(junk) == nil, "\(junk)")
        }
    }

    @Test func appendRemoveAndClear() {
        let q = WidgetActionQueue(defaults: TestDefaults.make())
        #expect(q.pending().isEmpty)
        let a = WidgetAction.addWater(at: now)
        let b = WidgetAction(kind: .markDone(eventId: "e"), day: LocalDate(now), at: now.addingTimeInterval(1))
        q.append(b); q.append(a)                                   // oldest first, whatever the order saved
        #expect(q.pending() == [a, b])
        q.remove(ids: [a.id])
        #expect(q.pending() == [b])
        q.clear()
        #expect(q.pending().isEmpty)
    }

    @Test func aRunawayQueueKeepsTheNewest() {
        let q = WidgetActionQueue(defaults: TestDefaults.make())
        for i in 0..<(WidgetActionQueue.maxPending + 5) {
            q.append(WidgetAction(id: "\(i)", kind: .addWater, day: LocalDate(now), at: now.addingTimeInterval(Double(i))))
        }
        #expect(q.pending().count == WidgetActionQueue.maxPending)
        #expect(q.pending().first?.id == "5")
    }

    @Test("the app draining while the widget appends never loses the new tap")
    func appAndWidgetInterleave() {
        let d = TestDefaults.make()
        let widget = WidgetActionQueue(defaults: d)
        let app = WidgetActionQueue(defaults: d)
        let first = WidgetAction.addWater(at: now)
        widget.append(first)
        let seenByApp = app.pending()                               // the app starts draining …
        let second = WidgetAction.addWater(at: now.addingTimeInterval(5))
        widget.append(second)                                       // … a tap lands meanwhile …
        app.remove(ids: Set(seenByApp.map(\.id)))                  // … and the app removes what it wrote
        #expect(app.pending() == [second])
    }

    @Test("many appends at once from separate queues all land")
    func concurrentAppends() async {
        let d = TestDefaults.make()
        nonisolated(unsafe) let shared = d
        await withTaskGroup(of: Void.self) { group in
            for i in 0..<50 {
                group.addTask {
                    WidgetActionQueue(defaults: shared).append(
                        WidgetAction(id: "t\(i)", kind: .addWater, day: LocalDate(now), at: now.addingTimeInterval(Double(i))))
                }
            }
        }
        #expect(WidgetActionQueue(defaults: d).pending().count == 50)
    }

    @Test("taps saved in the first build's list are still read, drained and cleared")
    func legacyList() throws {
        let d = TestDefaults.make()
        let old = WidgetAction.addWater(at: now)
        d.set(try JSONEncoder().encode([old]), forKey: WidgetActionQueue.legacyKey)
        let q = WidgetActionQueue(defaults: d)
        let new = WidgetAction.addWater(at: now.addingTimeInterval(1))
        q.append(new)
        #expect(q.pending() == [old, new])
        q.remove(ids: [old.id])
        #expect(q.pending() == [new])
        #expect(d.data(forKey: WidgetActionQueue.legacyKey) == nil)
        q.append(old)
        q.clear()
        #expect(q.pending().isEmpty)
    }

    @Test func pendingGlassesCountOnlyForTodayAndStopAtTheCap() {
        let yesterday = now.addingTimeInterval(-86_400)
        let actions = [WidgetAction.addWater(at: now), .addWater(at: now), .addWater(at: yesterday)]
        #expect(WidgetActionQueue.apply(actions, to: snapshot(water: 3), at: now).waterGlasses == 5)
        #expect(WidgetActionQueue.apply(actions, to: snapshot(water: 39), at: now).waterGlasses == WaterDay.maxGlasses)
        // Water off: stays off.
        #expect(WidgetActionQueue.apply(actions, to: snapshot(water: nil, waterGoal: nil), at: now).waterGlasses == nil)
    }

    @Test func eventsMarkedDoneLeaveNextUp() throws {
        let lunch = event("lunch", at(2026, 9, 30, 13)), dinner = event("dinner", at(2026, 9, 30, 19))
        let done = try #require(WidgetAction.markDone(widgetEventId: lunch.id, at: now))
        let s = WidgetActionQueue.apply([done], to: snapshot(events: [lunch, dinner]), at: now)
        #expect(s.nextEvents.map(\.id) == [dinner.id])
    }

    @Test func theWidgetsReadTheSnapshotWithPendingTapsOnTop() {
        let d = TestDefaults.make()
        WidgetSnapshotStore.save(snapshot(water: 2), defaults: d)
        WidgetActionQueue(defaults: d).append(.addWater(at: now))
        #expect(WidgetSnapshotStore.loadResolved(at: now, defaults: d)?.waterGlasses == 3)
        #expect(WidgetSnapshotStore.load(defaults: d)?.waterGlasses == 2)   // the saved one is untouched
    }

    @Test func theMidnightEntryDropsTodaysPendingGlasses() {
        let d = TestDefaults.make()
        WidgetSnapshotStore.save(snapshot(water: 2), defaults: d)
        WidgetActionQueue(defaults: d).append(.addWater(at: now))
        let midnight = WidgetSnapshotStore.timelineDates(from: now)[1]
        #expect(WidgetSnapshotStore.loadResolved(at: midnight, defaults: d)?.waterGlasses == 0)
    }

    @Test func afterMarkDoneTheNextItemOfTodayIsOffered() throws {
        let d = TestDefaults.make()
        let lunch = event("lunch", at(2026, 9, 30, 13)), dinner = event("dinner", at(2026, 9, 30, 19))
        WidgetSnapshotStore.save(snapshot(events: [lunch, dinner]), defaults: d)
        #expect(WidgetIntentHandler.markDone(widgetEventId: lunch.id, defaults: d, at: now, enabled: true))
        let shown = WidgetSnapshotStore.loadResolved(at: now, defaults: d)
        #expect(shown?.nextEvents.map(\.id) == [dinner.id])
        #expect(WidgetQuickActions.resolve(snapshot: shown, at: now, enabled: true).markDoneEventId == dinner.id)
    }

    @Test func plusOneGlassStopsOfferingItselfAtTheCapIncludingPendingTaps() {
        let d = TestDefaults.make()
        WidgetSnapshotStore.save(snapshot(water: WaterDay.maxGlasses - 1), defaults: d)
        #expect(WidgetIntentHandler.addWater(defaults: d, at: now, enabled: true))
        #expect(!WidgetIntentHandler.addWater(defaults: d, at: now, enabled: true))
        #expect(WidgetActionQueue(defaults: d).pending().count == 1)
    }

    @Test func deleteAllMyDataForgetsPendingTaps() {
        let widgets = TestDefaults.make()
        WidgetActionQueue(defaults: widgets).append(.addWater(at: now))
        AppReset.clearSettings(TestDefaults.make(), widgetDefaults: widgets)
        #expect(WidgetActionQueue(defaults: widgets).pending().isEmpty)
    }
}

@Suite("Widget buttons")
struct WidgetQuickActionsTests {
    private let lunch = event("lunch", at(2026, 9, 30, 13))
    private let tomorrow = event("breakfast", at(2026, 10, 1, 8))

    @Test func offMeansNoButtonsAtAll() {
        #expect(WidgetQuickActions.resolve(snapshot: snapshot(events: [lunch]), at: now, enabled: false) == .none)
        #expect(WidgetQuickActions.resolve(snapshot: nil, at: now, enabled: true) == .none)
    }

    @Test func allThreeWhenEverythingIsShown() {
        let a = WidgetQuickActions.resolve(snapshot: snapshot(events: [lunch]), at: now, enabled: true)
        #expect(a == WidgetQuickActions(addWater: true, weighIn: true, markDoneEventId: lunch.id))
    }

    @Test func plusOneGlassOnlyWhileWaterIsOnAndBelowTheCap() {
        #expect(!WidgetQuickActions.resolve(snapshot: snapshot(water: nil, waterGoal: nil), at: now, enabled: true).addWater)
        #expect(!WidgetQuickActions.resolve(snapshot: snapshot(water: WaterDay.maxGlasses), at: now, enabled: true).addWater)
    }

    @Test func whatToShowHidesWeighInAndMarkDone() {
        let a = WidgetQuickActions.resolve(
            snapshot: snapshot(hidden: [.bodyWeight, .schedule], events: [lunch]), at: now, enabled: true)
        #expect(!a.weighIn && a.markDoneEventId == nil && a.addWater)
    }

    @Test func markDoneIsOnlyForTodaysNextItem() {
        let a = WidgetQuickActions.resolve(snapshot: snapshot(events: [tomorrow]), at: now, enabled: true)
        #expect(a.markDoneEventId == nil)
    }
}

@Suite("Widget button intents")
struct WidgetIntentHandlerTests {
    @Test func plusOneGlassQueuesAGlassForToday() {
        let d = TestDefaults.make()
        WidgetSnapshotStore.save(snapshot(water: 2), defaults: d)
        #expect(WidgetIntentHandler.addWater(defaults: d, at: now, enabled: true))
        let pending = WidgetActionQueue(defaults: d).pending()
        #expect(pending.count == 1 && pending.first?.kind == .addWater && pending.first?.day == LocalDate(now))
    }

    @Test func plusOneGlassDoesNothingWhenOffOrWaterIsOff() {
        let d = TestDefaults.make()
        WidgetSnapshotStore.save(snapshot(water: 2), defaults: d)
        #expect(!WidgetIntentHandler.addWater(defaults: d, at: now, enabled: false))
        let noWater = TestDefaults.make()
        WidgetSnapshotStore.save(snapshot(water: nil, waterGoal: nil), defaults: noWater)
        #expect(!WidgetIntentHandler.addWater(defaults: noWater, at: now, enabled: true))
        #expect(!WidgetIntentHandler.addWater(defaults: TestDefaults.make(), at: now, enabled: true))  // no snapshot
        #expect(WidgetActionQueue(defaults: d).pending().isEmpty)
    }

    @Test func markDoneQueuesTheOccurrenceOnce() {
        let d = TestDefaults.make()
        #expect(WidgetIntentHandler.markDone(widgetEventId: "e1|2026-09-30", defaults: d, at: now, enabled: true))
        #expect(!WidgetIntentHandler.markDone(widgetEventId: "e1|2026-09-30", defaults: d, at: now, enabled: true))
        #expect(WidgetIntentHandler.markDone(widgetEventId: "e1|2026-10-01", defaults: d, at: now, enabled: true))
        #expect(!WidgetIntentHandler.markDone(widgetEventId: "junk", defaults: d, at: now, enabled: true))
        #expect(!WidgetIntentHandler.markDone(widgetEventId: "e2|2026-09-30", defaults: d, at: now, enabled: false))
        #expect(WidgetActionQueue(defaults: d).pending().map(\.kind) == [.markDone(eventId: "e1"), .markDone(eventId: "e1")])
    }
}

@Suite("Configurable widgets")
struct ConfigurableWidgetTests {
    @Test func todayOptionsNeedTheUnlockAndAtLeastOneNumber() {
        let caloriesOnly = TodayWidgetOptions(calories: true, macros: false, water: false)
        #expect(TodayWidgetOptions.resolve(caloriesOnly, unlocked: true) == caloriesOnly)
        #expect(TodayWidgetOptions.resolve(caloriesOnly, unlocked: false) == .all)
        #expect(TodayWidgetOptions.resolve(TodayWidgetOptions(calories: false, macros: false, water: false), unlocked: true) == .all)
    }

    @Test func nothingPickedShowsTheDefaults() {
        #expect(WidgetStatSelection.resolve([nil, nil, nil, nil], snapshot: snapshot()) == WidgetStat.defaultPicks)
        #expect(WidgetStatSelection.resolve([], snapshot: nil) == WidgetStat.defaultPicks)
    }

    @Test func picksKeepTheirOrderWithoutRepeatsOrGaps() {
        let picks: [WidgetStat?] = [.water, nil, .fat, .water, .weekSleep]
        #expect(WidgetStatSelection.resolve(picks, snapshot: snapshot()) == [.water, .fat, .weekSleep])
    }

    @Test func neverMoreThanFour() {
        let picks: [WidgetStat?] = WidgetStat.allCases
        #expect(WidgetStatSelection.resolve(picks, snapshot: snapshot()).count == WidgetStat.maxPicks)
    }

    @Test func statsOfHiddenAreasAndWaterOffDropOut() {
        let s = snapshot(water: nil, waterGoal: nil, hidden: [.meals])
        #expect(WidgetStatSelection.resolve([.calories, .water, .streak, .weekSleep], snapshot: s) == [.streak, .weekSleep])
        // Only unavailable picks: the defaults that are available.
        #expect(WidgetStatSelection.resolve([.calories, .water], snapshot: s) == [.streak])
    }

    @Test func readings() {
        let s = snapshot()
        #expect(WidgetStat.calories.reading(from: s) == WidgetStatReading(value: 1234, goal: 2000))
        #expect(WidgetStat.water.reading(from: s).progress == 3.0 / 8.0)
        #expect(WidgetStat.carbs.reading(from: s).progress == nil)
        #expect(WidgetStat.weekWorkouts.reading(from: s).value == 2)
        #expect(WidgetStat.weekMeals.reading(from: s).value == 2)
        #expect(WidgetStat.weekSleep.reading(from: s).value == 1)
        #expect(WidgetStat.streak.reading(from: s).value == 3)
        #expect(WidgetStatReading(value: 900, goal: 100).progress == 1)
    }

    @Test func everyStatHasTheAreaItBelongsTo() {
        #expect(WidgetStat.calories.area == .meals)
        #expect(WidgetStat.streak.area == .workouts)
        #expect(WidgetStat.weekSleep.area == .sleep)
        #expect(WidgetStat.water.area == nil)
    }

    @Test func weighInLinkRoundTrips() {
        #expect(WellnessDeepLink(url: WellnessDeepLink.weighIn.url) == .weighIn)
        #expect(WellnessDeepLink.weighIn.url.absoluteString == "wellness://weight/new")
    }
}
