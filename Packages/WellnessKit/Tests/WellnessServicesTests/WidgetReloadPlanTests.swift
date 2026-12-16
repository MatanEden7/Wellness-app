import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessServices

@Suite("Widget reload plan — reload only what changed")
struct WidgetReloadPlanTests {
    private let t0 = at(2026, 9, 30, 9)
    private let hour: TimeInterval = 3600

    private func base(_ updated: Date? = nil) -> WidgetSnapshot {
        WidgetSnapshot(todayKcal: 800, kcalGoal: 2200, todayProtein: 50, proteinGoal: 150,
                       workoutStreak: 3, nextEvents: [WidgetEvent(id: "e", title: "Legs", type: "workout",
                                                                 scheduledAt: at(2026, 9, 30, 18))],
                       updatedAt: updated ?? t0, waterGlasses: 2, waterGoal: 8)
    }

    @Test("every snapshot field belongs to exactly one part (or is global)")
    func fieldsCovered() {
        let stored = Set(Mirror(reflecting: base()).children.compactMap(\.label))
        let listed = WidgetReloadPlan.fields.values.flatMap { $0 } + WidgetReloadPlan.globalFields
        #expect(Set(listed) == stored, "classify new WidgetSnapshot fields in WidgetReloadPlan.fields")
        #expect(listed.count == Set(listed).count)
        #expect(Set(WidgetReloadPlan.fields.keys) == Set(WidgetReloadPlan.Part.allCases))
    }

    @Test("every widget kind has its parts, and every part reloads some kind")
    func kindsCovered() {
        #expect(Set(WidgetReloadPlan.parts.keys) == WidgetGallery.allKinds)
        #expect(WidgetReloadPlan.parts.values.allSatisfy { !$0.isEmpty })
        let used = WidgetReloadPlan.parts.values.reduce(into: Set<WidgetReloadPlan.Part>()) { $0.formUnion($1) }
        #expect(used == Set(WidgetReloadPlan.Part.allCases))
    }

    @Test("nothing changed: nothing reloads")
    func unchanged() {
        #expect(WidgetReloadPlan.kinds(old: base(), new: base()).isEmpty)
    }

    @Test("the first snapshot and a change of shown areas reload everything")
    func everything() {
        #expect(WidgetReloadPlan.kinds(old: nil, new: base()) == WidgetGallery.allKinds)
        var hidden = base(); hidden.hiddenAreas = ["sleep"]
        #expect(WidgetReloadPlan.kinds(old: base(), new: hidden) == WidgetGallery.allKinds)
    }

    @Test("logging food reloads the calorie widgets and nothing about sleep, weight or water")
    func food() {
        var new = base(); new.todayKcal += 350; new.todayProtein += 20
        let kinds = WidgetReloadPlan.kinds(old: base(), new: new)
        #expect(kinds.isSuperset(of: ["Home.calories", "Home.protein", "Home.nutrition", "TodayWidget",
                                      "LockScreenCalorie", "MyStatsWidget", "Home.todayStandBy"]))
        #expect(kinds.isDisjoint(with: ["Home.stat.sleep", "Home.stat.weight", "Home.water", "StreakWidget",
                                        "Home.fasting", "NextUpWidget", "Home.favoriteMeals"]))
    }

    @Test("a glass of water reloads the water widgets and the quick log")
    func water() {
        var new = base(); new.waterGlasses = 3
        let kinds = WidgetReloadPlan.kinds(old: base(), new: new)
        #expect(kinds.isSuperset(of: ["Home.water", "Home.quickLog", "TodayWidget", "Home.todayStandBy"]))
        #expect(!kinds.contains("Home.calories") && !kinds.contains("Home.stat.sleep"))
    }

    @Test("each part reloads exactly the kinds that read it", arguments: WidgetReloadPlan.Part.allCases)
    func perPart(_ part: WidgetReloadPlan.Part) {
        let expected = Set(WidgetReloadPlan.parts.filter { $0.value.contains(part) }.keys)
        #expect(WidgetReloadPlan.kinds(old: base(), new: changed(part)) == expected)
        #expect(WidgetReloadPlan.changedParts(old: base(), new: changed(part)) == [part])
    }

    private func changed(_ part: WidgetReloadPlan.Part) -> WidgetSnapshot {
        var s = base()
        switch part {
        case .nutrition: s.todayFat = 9
        case .water: s.waterGoal = 10
        case .schedule: s.nextWorkouts = [WidgetEvent(id: "w", title: "Run", type: "workout", scheduledAt: t0 + hour)]
        case .streak: s.workoutStreak = 4
        case .sleep: s.lastNightMinutes = 420
        case .weight: s.weightKg = 74
        case .health: s.steps = 5000
        case .fasting: s.fasting = WidgetFasting(active: .init(startedAt: t0, targetMinutes: 960), nextTargetMinutes: 960)
        case .insight: s.insight = "More protein"
        case .favorites: s.favoriteMeals = [WidgetFavoriteMeal(id: "f", name: "Oats", kcal: 300)]
        }
        return s
    }

    @Test("a widget tap reloads the kinds that show it, and only the controls with a value")
    func taps() {
        let water = WidgetReloadPlan.kinds(after: .addWater)
        #expect(water.contains("Home.water") && water.contains("Home.quickLog") && !water.contains("Home.calories"))
        #expect(WidgetReloadPlan.kinds(after: .stopFast).contains("Home.fasting"))
        #expect(WidgetReloadPlan.kinds(after: .startFast(targetMinutes: 960)) == WidgetReloadPlan.kinds(after: .stopFast))
        #expect(WidgetReloadPlan.kinds(after: .markDone(eventId: "e")).contains("NextUpWidget"))
        let meal = WidgetReloadPlan.kinds(after: .logMeal(templateId: "t", kcal: 300, protein: 20, carbs: 30, fat: 10))
        #expect(meal.contains("Home.calories") && !meal.contains("Home.water"))
        #expect(WidgetReloadPlan.controlKinds(after: .addWater) == ["Control.water"])
        #expect(WidgetReloadPlan.controlKinds(after: .stopFast) == ["Control.fast"])
        #expect(WidgetReloadPlan.controlKinds(after: .markDone(eventId: "e")).isEmpty)
    }

    /// Each tap changes exactly the part it is mapped to, through the real queue.
    @Test("the queue's on-screen change matches the tap's part")
    func tapPartsMatchTheQueue() {
        var s = base(); s.fasting = WidgetFasting(nextTargetMinutes: 960)
        let kinds: [WidgetAction.Kind] = [.addWater, .markDone(eventId: "e"), .startFast(targetMinutes: 960),
                                          .logMeal(templateId: "t", kcal: 300, protein: 20, carbs: 30, fat: 10)]
        let today = LocalDate(t0, calendar: .wellnessGregorian)
        s.nextEvents = [WidgetEvent(id: WidgetEventKey(eventId: "e", day: today).widgetEventId, title: "Legs",
                                    type: "workout", scheduledAt: at(2026, 9, 30, 18))]
        for kind in kinds {
            let action = WidgetAction(kind: kind, day: today, at: t0 + 60)
            let after = WidgetActionQueue.apply([action], to: s, at: t0 + 120)
            #expect(WidgetReloadPlan.changedParts(old: s, new: after) == [WidgetReloadPlan.part(for: kind)], "\(kind)")
        }
    }

    @Test("a write that only moves the clock reloads the 'stale' widgets at most once an hour")
    func stalenessOnly() {
        #expect(WidgetReloadPlan.kinds(old: base(), new: base(t0 + 59 * 60)).isEmpty)
        #expect(WidgetReloadPlan.kinds(old: base(), new: base(t0 + hour)) == WidgetReloadPlan.staleKinds)
        #expect(WidgetReloadPlan.staleKinds.contains("Home.calories"))
        #expect(!WidgetReloadPlan.staleKinds.contains("Home.nextWorkout"))
        // A clock that went back (another device, a restore) reloads them too.
        #expect(WidgetReloadPlan.kinds(old: base(), new: base(t0 - 60)) == WidgetReloadPlan.staleKinds)
    }
}

@Suite("Widget timeline policy — wake for the clock, not every 15 minutes")
struct WidgetTimelinePolicyTests {
    private let now = at(2026, 9, 30, 9)
    private let hour: TimeInterval = 3600

    @Test("asks again after the last entry, at most the backstop away, never sooner than 15 minutes")
    func refresh() {
        #expect(WidgetTimelinePolicy.refreshDate(entries: [now, now + 2 * hour], now: now) == now + 2 * hour)
        #expect(WidgetTimelinePolicy.refreshDate(entries: [now, now + 15 * hour], now: now) == now + 6 * hour)
        #expect(WidgetTimelinePolicy.refreshDate(entries: [now], now: now) == now + 6 * hour)
        #expect(WidgetTimelinePolicy.refreshDate(entries: [now, now + 60], now: now) == now + 15 * 60)
    }

    @Test("a day of refreshes: a handful, not 96")
    func perDay() {
        var t = now, count = 0
        while t < now + 24 * hour {
            let entries = WidgetTimelinePolicy.entryDates(snapshot: nil, from: t)
            t = WidgetTimelinePolicy.refreshDate(entries: entries, now: t); count += 1
        }
        #expect(count <= 6)
    }

    @Test("entries: now, midnight, the fast's goal, each event start, the stale moment")
    func entries() {
        let s = WidgetSnapshot(
            nextEvents: [WidgetEvent(id: "e", title: "Meal", type: "meal", scheduledAt: now + 2 * hour)],
            updatedAt: now - hour,
            nextWorkouts: [WidgetEvent(id: "w", title: "Legs", type: "workout", scheduledAt: now + 4 * hour)],
            fasting: WidgetFasting(active: .init(startedAt: now - 10 * hour, targetMinutes: 16 * 60),
                                   nextTargetMinutes: 960))
        let midnight = at(2026, 10, 1, 0)
        #expect(WidgetTimelinePolicy.entryDates(snapshot: s, from: now) == [now, midnight])
        #expect(WidgetTimelinePolicy.entryDates(snapshot: s, from: now, fastGoal: true) == [now, now + 6 * hour, midnight])
        #expect(WidgetTimelinePolicy.entryDates(snapshot: s, from: now, events: true)
                == [now, now + 2 * hour + 1, now + 4 * hour + 1, midnight])
        #expect(WidgetTimelinePolicy.entryDates(snapshot: s, from: now, staleness: true) == [now, now + 5 * hour, midnight])
    }

    @Test("past moments and ones beyond midnight and the backstop wait for the next timeline")
    func horizon() {
        let late = at(2026, 9, 30, 23)
        let s = WidgetSnapshot(
            nextEvents: [WidgetEvent(id: "p", title: "Past", type: "meal", scheduledAt: late - hour),
                         WidgetEvent(id: "f", title: "Far", type: "meal", scheduledAt: late + 10 * hour)],
            updatedAt: late)
        #expect(WidgetTimelinePolicy.entryDates(snapshot: s, from: late, events: true) == [late, at(2026, 10, 1, 0)])
    }
}
