import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessServices

// Every Home widget on the iOS Home Screen and Lock Screen (§25): the snapshot's new
// fields (encode, decode, freshness, building), the kind → content mapping, the
// gallery gate, and the start / stop fast button.

private let now = at(2026, 9, 30, 12, 0)
private let targets = EffectiveTargets(kcal: 2200, protein: 150, carbs: 250, fat: 70)
private let allPro = Set(ProFeature.allCases.map(\.rawValue))

private func full(hidden: [AppArea] = [], fasting: WidgetFasting? = WidgetFasting(nextTargetMinutes: 960)) -> WidgetSnapshot {
    WidgetSnapshot(
        todayKcal: 1200, kcalGoal: 2000, todayProtein: 90, proteinGoal: 150,
        todayCarbs: 140, todayFat: 50, workoutStreak: 4, lastWorkoutDate: at(2026, 9, 30, 7),
        nextEvents: [], weekAdherence: [], updatedAt: now,
        waterGlasses: 3, waterGoal: 8, hiddenAreas: hidden.isEmpty ? nil : hidden.map(\.rawValue),
        steps: 6500, lastNightMinutes: 450, lastNightEndedAt: at(2026, 9, 30, 6, 30), sleepGoalHours: 8,
        weightKg: 74.5, weightRecordedAt: at(2026, 9, 29, 8),
        weightTrend: [WidgetWeightPoint(date: at(2026, 9, 1, 8), kg: 76),
                      WidgetWeightPoint(date: at(2026, 9, 29, 8), kg: 74.5)],
        nextWorkouts: [WidgetEvent(id: "w|2026-09-30", title: "Legs", type: "workout", scheduledAt: at(2026, 9, 30, 18))],
        todayWorkoutsDone: 1, todayWorkoutsPlanned: 2,
        fasting: fasting)
}

@Suite("Home Screen widgets: snapshot")
struct HomeScreenSnapshotTests {
    @Test("every new field survives encode → decode")
    func roundTrip() throws {
        var s = full(hidden: [.insights])
        s.fasting = WidgetFasting(active: .init(startedAt: at(2026, 9, 30, 8), targetMinutes: 960), nextTargetMinutes: 960)
        let data = try JSONEncoder().encode(s)
        #expect(try JSONDecoder().decode(WidgetSnapshot.self, from: data) == s)
    }

    @Test("a snapshot saved before these fields still decodes, with them empty")
    func legacyDecodes() throws {
        let old = """
        {"todayKcal":500,"kcalGoal":2000,"todayProtein":20,"proteinGoal":150,"todayCarbs":0,"todayFat":0,
         "workoutStreak":2,"nextEvents":[],"weekAdherence":[],"updatedAt":780000000}
        """
        let s = try JSONDecoder().decode(WidgetSnapshot.self, from: Data(old.utf8))
        #expect(s.todayKcal == 500)
        #expect(s.steps == nil && s.weightKg == nil && s.weightTrend == nil && s.fasting == nil)
        #expect(s.nextWorkouts == nil && s.lastNightMinutes == nil && s.todayWorkoutsDone == nil)
    }

    @Test("the store round-trips it through the app group defaults")
    func storeRoundTrip() {
        let d = TestDefaults.make()
        WidgetSnapshotStore.save(full(), defaults: d)
        #expect(WidgetSnapshotStore.load(defaults: d) == full())
    }

    @Test("after midnight: steps and today's workouts zero, last night drops, the plan is unknown")
    func resolvesNextDay() {
        let s = full().resolved(at: at(2026, 10, 1, 9))
        #expect(s.steps == 0)
        #expect(s.todayWorkoutsDone == 0)
        #expect(s.todayWorkoutsPlanned == nil)
        #expect(s.lastNightMinutes == nil && s.lastNightEndedAt == nil)
        #expect(s.nextWorkouts == [])                     // yesterday's 18:00 has passed
        #expect(s.weightKg == 74.5)                       // the latest weigh-in stays
    }

    @Test("same day: a workout already started drops out of next workouts")
    func nextWorkoutsDropPast() {
        #expect(full().resolved(at: at(2026, 9, 30, 17)).nextWorkouts?.count == 1)
        #expect(full().resolved(at: at(2026, 9, 30, 19)).nextWorkouts == [])
    }

    @Test("hidden areas blank their fields before the snapshot is saved")
    func areasBlankFields() {
        let choices = AreaChoices(hidden: [.sleep, .bodyWeight, .workouts])
        let s = choices.apply(to: full())
        #expect(s.lastNightMinutes == nil)
        #expect(s.weightKg == nil && s.weightTrend == nil)
        #expect(s.nextWorkouts == nil && s.todayWorkoutsDone == nil && s.workoutStreak == 0)
        #expect(s.steps == 6500)                          // no area of its own
    }
}

@Suite("Home Screen widgets: building")
struct HomeScreenBuilderTests {
    @Test("steps, last night, weight and the 30-day trend")
    func healthSleepWeight() {
        let input = WidgetSnapshotBuilder.Input(
            sleep: [Fixture.sleep(id: "a", startedAt: at(2026, 9, 29, 23), endedAt: at(2026, 9, 30, 6, 30)),
                    Fixture.sleep(id: "old", startedAt: at(2026, 9, 28, 23), endedAt: at(2026, 9, 29, 7))],
            targets: targets,
            steps: 4321,
            weights: [Fixture.bodyWeight(id: "1", recordedAt: at(2026, 8, 1, 8), kg: 80),   // older than 30 days
                      Fixture.bodyWeight(id: "3", recordedAt: at(2026, 9, 29, 8), kg: 74),
                      Fixture.bodyWeight(id: "2", recordedAt: at(2026, 9, 10, 8), kg: 75)],
            sleepGoalHours: 7.5)
        let s = WidgetSnapshotBuilder.build(input, now: now)
        #expect(s.steps == 4321)
        #expect(s.lastNightMinutes == 450)
        #expect(s.lastNightEndedAt == at(2026, 9, 30, 6, 30))
        #expect(s.sleepGoalHours == 7.5)
        #expect(s.weightKg == 74)
        #expect(s.weightTrend?.map(\.kg) == [75, 74])     // oldest first, last 30 days only
    }

    @Test("no weigh-ins, no night today: those fields stay empty")
    func emptyStays() {
        let s = WidgetSnapshotBuilder.build(.init(targets: targets), now: now)
        #expect(s.weightKg == nil && s.weightTrend == nil && s.lastNightMinutes == nil && s.steps == nil)
        #expect(s.fasting == nil)
    }

    @Test("next workouts come from workout events only; today's counts done and planned")
    func workouts() {
        let today = LocalDate(now)
        let upcoming: [LocalDate: [ScheduledEvent]] = [
            today: [Fixture.event(id: "lunch", type: .meal, scheduledAt: at(2026, 9, 30, 13)),
                    Fixture.event(id: "am", type: .workout, scheduledAt: at(2026, 9, 30, 7)),
                    Fixture.event(id: "pm", type: .workout, scheduledAt: at(2026, 9, 30, 18))],
            today.adding(days: 1): [Fixture.event(id: "tue", type: .workout, scheduledAt: at(2026, 10, 1, 7))],
        ]
        let input = WidgetSnapshotBuilder.Input(
            sessions: [Fixture.session(id: "s", startedAt: at(2026, 9, 30, 7), endedAt: at(2026, 9, 30, 8))],
            upcoming: upcoming, targets: targets)
        let s = WidgetSnapshotBuilder.build(input, now: now)
        #expect(s.nextWorkouts?.map { WidgetEventKey($0.id)?.eventId } == ["pm", "tue"])
        #expect(s.todayWorkoutsDone == 1)
        #expect(s.todayWorkoutsPlanned == 2)
    }

    @Test("fasting: only when on for the user, with the running fast and the next length")
    func fasting() {
        let running = FastingSession(startedAt: at(2026, 9, 30, 8), targetMinutes: 960, preset: .sixteenEight, updatedAt: now)
        let on = WidgetSnapshotBuilder.build(
            .init(targets: targets, fastingActive: running, fastingNextTargetMinutes: 960), now: now)
        #expect(on.fasting == WidgetFasting(active: .init(startedAt: at(2026, 9, 30, 8), targetMinutes: 960),
                                            nextTargetMinutes: 960))
        let idle = WidgetSnapshotBuilder.build(.init(targets: targets, fastingNextTargetMinutes: 1080), now: now)
        #expect(idle.fasting == WidgetFasting(active: nil, nextTargetMinutes: 1080))
        let off = WidgetSnapshotBuilder.build(.init(targets: targets, fastingActive: running), now: now)
        #expect(off.fasting == nil)
    }
}

@Suite("Home Screen widgets: kind → content")
struct HomeScreenContentTests {
    private func content(_ kind: HomeScreenWidgetKind, _ s: WidgetSnapshot? = full(),
                         family: HomeWidgetFamily = .small, unlocked: Set<String>? = allPro,
                         subscription: Bool = true, flags: Bool = true) -> HomeWidgetContent {
        kind.content(snapshot: s, family: family, at: now, unlocked: unlocked, subscriptionEnabled: subscription,
                     flagOn: { _ in flags })
    }

    @Test("every kind has a widget kind string of its own and a Home card")
    func kindsAreDistinct() {
        let kinds = HomeScreenWidgetKind.allCases.map(\.widgetKind)
        #expect(Set(kinds).count == HomeScreenWidgetKind.allCases.count)
        #expect(HomeScreenWidgetKind.allCases.count == 15)
        #expect(HomeScreenWidgetKind.calories.widgetKind == "Home.calories")
    }

    @Test("the Lock Screen carries exactly the key metrics")
    func lockScreenKinds() {
        #expect(Set(HomeScreenWidgetKind.allCases.filter(\.onLockScreen))
                == [.calories, .protein, .water, .steps, .fastTimer, .nextWorkout, .streak])
    }

    @Test("numbers with goals")
    func metricsWithGoals() {
        #expect(content(.calories) == .metric(HomeScreenWidgetMetric(value: 1200, goal: 2000, unit: .kcal)))
        #expect(content(.protein) == .metric(HomeScreenWidgetMetric(value: 90, goal: 150, unit: .grams)))
        #expect(content(.water) == .metric(HomeScreenWidgetMetric(value: 3, goal: 8, unit: .glasses)))
        #expect(content(.sleep) == .metric(HomeScreenWidgetMetric(value: 7.5, goal: 8, unit: .hours)))
        #expect(content(.lastNight) == content(.sleep))
        #expect(content(.todayWorkouts) == .metric(HomeScreenWidgetMetric(value: 1, goal: 2, unit: .workouts)))
    }

    @Test("numbers without goals")
    func metricsWithoutGoals() {
        #expect(content(.carbs) == .metric(HomeScreenWidgetMetric(value: 140, unit: .grams)))
        #expect(content(.fat) == .metric(HomeScreenWidgetMetric(value: 50, unit: .grams)))
        #expect(content(.steps) == .metric(HomeScreenWidgetMetric(value: 6500, unit: .steps)))
        #expect(content(.weight) == .metric(HomeScreenWidgetMetric(value: 74.5, unit: .kg)))
        #expect(content(.streak) == .metric(HomeScreenWidgetMetric(value: 4, unit: .days)))
    }

    @Test("a zero goal reads as no goal; progress is capped at 1")
    func goals() {
        var s = full()
        s.kcalGoal = 0
        #expect(content(.calories, s) == .metric(HomeScreenWidgetMetric(value: 1200, unit: .kcal)))
        let over = HomeScreenWidgetMetric(value: 2500, goal: 2000, unit: .kcal)
        #expect(over.progress == 1 && over.remaining == 0)
        #expect(HomeScreenWidgetMetric(value: 500, goal: 2000, unit: .kcal).remaining == 1500)
    }

    @Test("trend, next workout, fasting and quick log")
    func shapes() {
        let s = full()
        #expect(content(.weightTrend) == .trend(points: s.weightTrend ?? [], changeKg: -1.5))
        #expect(content(.nextWorkout) == .event(s.nextWorkouts![0]))
        #expect(content(.fastTimer) == .fastIdle(targetMinutes: 960))
        #expect(content(.quickLog) == .quickLog(HomeWidgetQuickLog(water: true, meal: true, weight: true, fast: true)))
        var running = s
        let active = WidgetFasting.Active(startedAt: at(2026, 9, 30, 8), targetMinutes: 960)
        running.fasting = WidgetFasting(active: active, nextTargetMinutes: 960)
        #expect(content(.fastTimer, running) == .fastRunning(active))
    }

    @Test("nothing yet: empty, not zero")
    func empty() {
        var s = full()
        s.steps = nil; s.weightKg = nil; s.weightTrend = [s.weightTrend![0]]; s.nextWorkouts = []
        s.lastNightMinutes = nil
        for kind in [HomeScreenWidgetKind.steps, .weight, .weightTrend, .nextWorkout, .sleep, .lastNight] {
            #expect(content(kind, s) == .empty, "\(kind)")
        }
        #expect(content(.calories, nil) == .noSnapshot)
    }

    @Test("a hidden area blanks its kinds; water off blanks water")
    func hiddenAreas() {
        let s = full(hidden: [.meals, .sleep, .bodyWeight, .workouts])
        for kind in [HomeScreenWidgetKind.calories, .protein, .carbs, .fat, .sleep, .lastNight,
                     .weight, .weightTrend, .nextWorkout, .todayWorkouts, .streak] {
            #expect(content(kind, s) == .hidden, "\(kind)")
        }
        #expect(content(.steps, s) != .hidden)
        var noWater = full()
        noWater.waterGlasses = nil
        #expect(content(.water, noWater) == .hidden)
        // Quick log keeps only what applies; with nothing left it is hidden.
        #expect(content(.quickLog, s) == .quickLog(HomeWidgetQuickLog(water: true, meal: false, weight: false, fast: true)))
        var bare = full(hidden: [.meals, .bodyWeight], fasting: nil)
        bare.waterGlasses = nil
        #expect(content(.quickLog, bare) == .hidden)
    }

    @Test("Pro: the fasting timer needs fasting; large needs Custom Home")
    func pro() {
        // Flags on, subscription on: what the app shared decides.
        #expect(content(.fastTimer, unlocked: ["customHome"]) == .locked(.fasting))
        #expect(content(.calories, family: .large, unlocked: ["fasting"]) == .locked(.customHome))
        #expect(content(.calories, family: .large, unlocked: allPro) == content(.calories))
        // Subscription off: the flag alone decides.
        #expect(content(.fastTimer, unlocked: nil, subscription: false) == .fastIdle(targetMinutes: 960))
        // Flags off: hidden, never a Pro note for something not on sale.
        #expect(content(.fastTimer, flags: false) == .hidden)
        #expect(content(.calories, family: .large, flags: false) == .hidden)
        // Small and medium never need Pro.
        #expect(content(.calories, family: .medium, unlocked: nil, flags: false) == content(.calories))
    }

    @Test("the shipped flags: the fasting timer and large stay hidden")
    func shippedFlags() {
        let shipped = HomeScreenWidgetKind.fastTimer.content(snapshot: full(), at: now, unlocked: allPro)
        #expect(shipped == (ProFeature.fasting.isFlagOn ? .fastIdle(targetMinutes: 960) : .hidden))
    }

    @Test("a fast the user has no access to is never offered in quick log")
    func quickLogFastNeedsPro() {
        guard case .quickLog(let log) = content(.quickLog, unlocked: []) else { Issue.record("no quick log"); return }
        #expect(!log.fast)
    }

    @Test("each kind opens the part of the app it is about")
    func deepLinks() {
        #expect(HomeScreenWidgetKind.calories.deepLink == .meals)
        #expect(HomeScreenWidgetKind.lastNight.deepLink == .sleep)
        #expect(HomeScreenWidgetKind.weightTrend.deepLink == .analytics)
        #expect(HomeScreenWidgetKind.nextWorkout.deepLink == .calendar)
        #expect(HomeScreenWidgetKind.quickLog.deepLink == .dashboard)
    }
}

@Suite("Home Screen widgets: gallery gate")
struct HomeScreenGateTests {
    @Test("the shipped flags keep them out of the gallery")
    func shippedOff() {
        #expect(ReleaseScope.showsHomeEditor == false)
        for kind in HomeScreenWidgetKind.allCases {
            #expect(HomeScreenWidgetGate.families(kind, unlocked: allPro).isEmpty)
        }
    }

    @Test("on: small and medium free; Lock Screen only for the key metrics")
    func familiesWhenOn() {
        let calories = HomeScreenWidgetGate.families(
            .calories, enabled: true, unlocked: [], subscriptionEnabled: true, flagOn: { _ in true })
        #expect(calories.prefix(2) == [.small, .medium])
        #expect(calories.contains(.circular) && calories.contains(.rectangular) && calories.contains(.inline))
        #expect(!calories.contains(.large))               // large is Pro Custom Home
        let carbs = HomeScreenWidgetGate.families(
            .carbs, enabled: true, unlocked: [], subscriptionEnabled: true, flagOn: { _ in true })
        #expect(carbs == [.small, .medium])
    }

    @Test("large follows Pro Custom Home with the ProFeatures rule")
    func large() {
        func families(_ unlocked: Set<String>?, subscription: Bool, flags: Bool) -> [HomeWidgetFamily] {
            HomeScreenWidgetGate.families(.carbs, enabled: true, unlocked: unlocked,
                                          subscriptionEnabled: subscription, flagOn: { _ in flags })
        }
        #expect(families(["customHome"], subscription: true, flags: true).contains(.large))
        #expect(!families(["fasting"], subscription: true, flags: true).contains(.large))
        #expect(families(nil, subscription: false, flags: true).contains(.large))
        #expect(!families(allPro, subscription: false, flags: false).contains(.large))
    }

    @Test("the fasting timer leaves the gallery while its Pro flag is off, stays while only locked")
    func fastingFlag() {
        #expect(HomeScreenWidgetGate.families(.fastTimer, enabled: true, unlocked: allPro,
                                              subscriptionEnabled: false, flagOn: { _ in false }).isEmpty)
        #expect(!HomeScreenWidgetGate.families(.fastTimer, enabled: true, unlocked: [],
                                               subscriptionEnabled: true, flagOn: { _ in true }).isEmpty)
    }

    @Test("unlocked: flag first, then the subscription, then what the app shared")
    func unlockedRule() {
        let on: (ProFeature) -> Bool = { _ in true }
        #expect(HomeScreenWidgetGate.unlocked(.fasting, unlocked: nil, subscriptionEnabled: false, flagOn: on))
        #expect(!HomeScreenWidgetGate.unlocked(.fasting, unlocked: nil, subscriptionEnabled: true, flagOn: on))
        #expect(!HomeScreenWidgetGate.unlocked(.fasting, unlocked: ["customHome"], subscriptionEnabled: true, flagOn: on))
        #expect(HomeScreenWidgetGate.unlocked(.fasting, unlocked: ["fasting"], subscriptionEnabled: true, flagOn: on))
        #expect(!HomeScreenWidgetGate.unlocked(.fasting, unlocked: allPro, subscriptionEnabled: false, flagOn: { _ in false }))
    }
}

@Suite("Home Screen widgets: start / stop fast")
struct HomeScreenFastButtonTests {
    private let on: (ProFeature) -> Bool = { _ in true }

    private func setUp(_ fasting: WidgetFasting?) -> UserDefaults {
        let d = TestDefaults.make()
        var s = full(fasting: fasting)
        s.updatedAt = now
        WidgetSnapshotStore.save(s, defaults: d)
        WidgetProState.save(.allOn, defaults: d)
        return d
    }

    @Test("a tap starts the fast at once on the widget, then a second tap stops it")
    func toggles() {
        let d = setUp(WidgetFasting(nextTargetMinutes: 960))
        #expect(WidgetIntentHandler.toggleFast(defaults: d, at: now, enabled: true, subscriptionEnabled: false, flagOn: on))
        #expect(WidgetSnapshotStore.loadResolved(at: now, defaults: d)?.fasting?.active
                == .init(startedAt: now, targetMinutes: 960))
        let later = now.addingTimeInterval(3600)
        #expect(WidgetIntentHandler.toggleFast(defaults: d, at: later, enabled: true, subscriptionEnabled: false, flagOn: on))
        #expect(WidgetSnapshotStore.loadResolved(at: later, defaults: d)?.fasting?.active == nil)
        #expect(WidgetActionQueue(defaults: d).pending().map(\.kind) == [.startFast(targetMinutes: 960), .stopFast])
    }

    @Test("off, locked or fasting off for the user: nothing is queued")
    func refused() {
        let d = setUp(WidgetFasting(nextTargetMinutes: 960))
        #expect(!WidgetIntentHandler.toggleFast(defaults: d, at: now, enabled: false, subscriptionEnabled: false, flagOn: on))
        #expect(!WidgetIntentHandler.toggleFast(defaults: d, at: now, enabled: true, subscriptionEnabled: false,
                                                flagOn: { _ in false }))
        WidgetProState.save(ProFeatures(enabled: []), defaults: d)
        #expect(!WidgetIntentHandler.toggleFast(defaults: d, at: now, enabled: true, subscriptionEnabled: true, flagOn: on))
        let none = setUp(nil)
        #expect(!WidgetIntentHandler.toggleFast(defaults: none, at: now, enabled: true, subscriptionEnabled: false, flagOn: on))
        #expect(WidgetActionQueue(defaults: d).pending().isEmpty)
        #expect(WidgetActionQueue(defaults: none).pending().isEmpty)
    }

    @Test("queued start / stop apply in order on top of the saved fast")
    func applyInOrder() {
        let active = WidgetFasting.Active(startedAt: at(2026, 9, 30, 6), targetMinutes: 960)
        let s = full(fasting: WidgetFasting(active: active, nextTargetMinutes: 960))
        let day = LocalDate(now)
        let stop = WidgetAction(kind: .stopFast, day: day, at: now)
        let start = WidgetAction(kind: .startFast(targetMinutes: 720), day: day, at: now.addingTimeInterval(60))
        #expect(WidgetActionQueue.apply([stop], to: s, at: now).fasting?.active == nil)
        #expect(WidgetActionQueue.apply([stop, start], to: s, at: now).fasting?.active
                == .init(startedAt: now.addingTimeInterval(60), targetMinutes: 720))
        // A start while one is running changes nothing.
        #expect(WidgetActionQueue.apply([start], to: s, at: now).fasting?.active == active)
    }
}
