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
        fasting: fasting,
        healthConnected: true, activeEnergyKcal: 410, heartRate: 62,
        todayEventsDone: 2, todayEventsTotal: 5, insight: "Sleep more")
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
        #expect(s.activeEnergyKcal == 0)
        #expect(s.todayEventsDone == nil && s.todayEventsTotal == nil)
        #expect(s.heartRate == 62)                        // "latest", not today's
    }

    @Test("same day: a workout already started drops out of next workouts")
    func nextWorkoutsDropPast() {
        #expect(full().resolved(at: at(2026, 9, 30, 17)).nextWorkouts?.count == 1)
        #expect(full().resolved(at: at(2026, 9, 30, 19)).nextWorkouts == [])
    }

    @Test("hidden areas blank their fields before the snapshot is saved")
    func areasBlankFields() {
        let choices = AreaChoices(hidden: [.sleep, .bodyWeight, .workouts, .schedule, .insights])
        let s = choices.apply(to: full())
        #expect(s.todayEventsDone == nil && s.todayEventsTotal == nil && s.insight == nil)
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
        #expect(s.todayEventsTotal == 3 && s.todayEventsDone == 0)
    }

    @Test("Health and the insight: carried only while Health is connected")
    func healthAndInsight() {
        let on = WidgetSnapshotBuilder.build(
            .init(targets: targets, healthConnected: true, activeEnergyKcal: 300, heartRate: 58, insight: "Hi"), now: now)
        #expect(on.healthConnected == true && on.activeEnergyKcal == 300 && on.heartRate == 58)
        #expect(on.insight == "Hi")
        let off = WidgetSnapshotBuilder.build(
            .init(targets: targets, healthConnected: false, activeEnergyKcal: 300, heartRate: 58), now: now)
        #expect(off.healthConnected == false && off.activeEnergyKcal == nil && off.heartRate == nil)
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
                         subscription: Bool = true, flags: Bool = true) -> HomeScreenWidgetContent {
        kind.content(snapshot: s, family: family, at: now, unlocked: unlocked, subscriptionEnabled: subscription,
                     flagOn: { _ in flags })
    }

    private func reading(_ kind: HomeScreenWidgetKind, _ s: WidgetSnapshot = full()) -> HomeWidgetReading? {
        content(kind, s).reading
    }

    @Test("one Home Screen kind per single-metric Home widget, same ids")
    func kindsMirrorHome() {
        let single = Set(HomeCardKind.allCases.filter { !$0.isCombined })
        #expect(Set(HomeScreenWidgetKind.allCases.map(\.homeCard)) == single.union([.nutrition]))
        for kind in HomeScreenWidgetKind.allCases {
            #expect(HomeCardKind(rawValue: kind.rawValue) == kind.homeCard, "\(kind)")
        }
        #expect(Set(HomeScreenWidgetKind.allCases.map(\.widgetKind)).count == HomeScreenWidgetKind.allCases.count)
        #expect(HomeScreenWidgetKind.calories.widgetKind == "Home.calories")
    }

    @Test("the Lock Screen carries exactly the key metrics")
    func lockScreenKinds() {
        #expect(Set(HomeScreenWidgetKind.allCases.filter(\.onLockScreen))
                == [.calories, .protein, .water, .steps, .fastTimer, .nextWorkout, .streak])
    }

    @Test("the reading is exactly the in-app widget's, from the same inputs")
    func sameAsInApp() {
        let s = full()
        for kind in HomeScreenWidgetKind.allCases where kind != .quickLog && kind != .nutrition {
            let inApp = HomeWidgetReading.make(kind.homeCard, HomeWidgetInputs(snapshot: s, now: now))
            #expect(content(kind, s) == .reading(inApp), "\(kind)")
        }
    }

    @Test("the snapshot feeds every widget: numbers with goals")
    func numbers() {
        #expect(reading(.calories)?.value == 1200 && reading(.calories)?.goal == 2000)
        #expect(reading(.protein)?.value == 90 && reading(.protein)?.goal == 150)
        #expect(reading(.water)?.value == 3 && reading(.water)?.goal == 8)
        #expect(reading(.sleep)?.value == 7.5 && reading(.sleep)?.goal == 8)
        #expect(reading(.lastNight)?.value == 7.5)
        #expect(reading(.lastNight)?.date == at(2026, 9, 30, 6, 30).addingTimeInterval(-450 * 60))
        #expect(reading(.weight)?.value == 74.5)
        #expect(reading(.weightTrend)?.change == -1.5)
        #expect(reading(.steps)?.value == 6500)
        #expect(reading(.activeEnergy)?.value == 410)
        #expect(reading(.heartRate)?.value == 62)
        #expect(reading(.streak)?.value == 4)
        #expect(reading(.todayWorkouts)?.value == 1)
        #expect(reading(.todaySchedule)?.value == 2 && reading(.todaySchedule)?.goal == 5)
        #expect(reading(.nextWorkout)?.text == "Legs")
        #expect(reading(.insights)?.text == "Sleep more")
    }

    @Test("fasting: idle says not fasting; running shows elapsed toward the goal")
    func fasting() {
        #expect(reading(.fastTimer)?.empty == .notFasting)
        var running = full()
        running.fasting = WidgetFasting(active: .init(startedAt: at(2026, 9, 30, 8), targetMinutes: 960),
                                        nextTargetMinutes: 960)
        let r = reading(.fastTimer, running)
        #expect(r?.value == 240 && r?.goal == 960 && r?.date == at(2026, 9, 30, 8))
    }

    @Test("nothing yet: a clean message, not zero")
    func empty() {
        var s = full()
        s.steps = nil; s.activeEnergyKcal = nil; s.weightKg = nil; s.weightTrend = nil; s.nextWorkouts = []
        s.lastNightMinutes = nil; s.lastNightEndedAt = nil; s.insight = nil
        #expect(reading(.steps, s)?.empty == .noData)
        #expect(reading(.activeEnergy, s)?.empty == .noData)
        #expect(reading(.weight, s)?.empty == .noData)
        #expect(reading(.weightTrend, s)?.empty == .noWeighIns)
        #expect(reading(.nextWorkout, s)?.empty == .nothingPlanned)
        #expect(reading(.lastNight, s)?.empty == .noData)
        #expect(reading(.insights, s)?.empty == .noData)
        s.healthConnected = false
        #expect(reading(.steps, s)?.empty == .connectHealth)
        #expect(content(.calories, nil) == .noSnapshot)
    }

    @Test("an older snapshot (no new fields) still reads, with the new widgets empty")
    func olderSnapshot() {
        let old = WidgetSnapshot(todayKcal: 500, kcalGoal: 2000, workoutStreak: 2, updatedAt: now)
        #expect(content(.calories, old).reading?.value == 500)
        #expect(content(.weight, old).reading?.empty == .noData)
        #expect(content(.steps, old).reading?.empty == .connectHealth)
    }

    @Test("a hidden area blanks its kinds; water off blanks water")
    func hiddenAreas() {
        let s = full(hidden: [.meals, .sleep, .bodyWeight, .workouts, .schedule, .insights])
        for kind in [HomeScreenWidgetKind.calories, .protein, .carbs, .fat, .sleep, .lastNight,
                     .weight, .weightTrend, .nextWorkout, .todayWorkouts, .streak, .todaySchedule, .insights] {
            #expect(content(kind, s) == .hidden, "\(kind)")
        }
        #expect(content(.steps, s) != .hidden)
        var noWater = full()
        noWater.waterGlasses = nil
        #expect(content(.water, noWater) == .hidden)
        #expect(content(.fastTimer, full(fasting: nil)) == .hidden)
        // Quick log keeps only what applies; with nothing left it is hidden.
        #expect(content(.quickLog, s) == .quickLog(HomeWidgetQuickLog(water: true, meal: false, weight: false, fast: true)))
        var bare = full(hidden: [.meals, .bodyWeight], fasting: nil)
        bare.waterGlasses = nil
        #expect(content(.quickLog, bare) == .hidden)
    }

    @Test("Pro: the fasting timer needs fasting; sizes are free")
    func pro() {
        #expect(content(.fastTimer, unlocked: ["customHome"]) == .locked(.fasting))
        #expect(content(.fastTimer, unlocked: nil, subscription: false) == content(.fastTimer))
        #expect(content(.fastTimer, flags: false) == .hidden)
        // As in the app (sizes aren't Pro), every size draws the same reading.
        #expect(content(.calories, family: .large, unlocked: nil, flags: false) == content(.calories))
        #expect(content(.calories, family: .medium, unlocked: nil, flags: false) == content(.calories))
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

    @Test("on: small, medium and large free; Lock Screen only for the key metrics")
    func familiesWhenOn() {
        let calories = HomeScreenWidgetGate.families(
            .calories, enabled: true, unlocked: [], subscriptionEnabled: true, flagOn: { _ in true })
        #expect(calories == [.small, .medium, .large, .circular, .rectangular, .inline])
        let carbs = HomeScreenWidgetGate.families(
            .carbs, enabled: true, unlocked: [], subscriptionEnabled: true, flagOn: { _ in true })
        #expect(carbs == [.small, .medium, .large])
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

@Suite("Home Screen widgets: per-widget settings (Pro)")
struct HomeScreenSettingsTests {
    private let both = HomeWidgetOptions(showsRemaining: true, hidesTrend: true)
    private let on: (ProFeature) -> Bool = { _ in true }

    @Test("settings apply only with Pro Custom Home, as in the app")
    func gated() {
        let k = HomeScreenWidgetKind.calories
        #expect(k.effectiveOptions(both, unlocked: ["customHome"], subscriptionEnabled: true, flagOn: on) == both)
        #expect(k.effectiveOptions(both, unlocked: ["fasting"], subscriptionEnabled: true, flagOn: on) == .standard)
        #expect(k.effectiveOptions(both, unlocked: nil, subscriptionEnabled: false, flagOn: on) == both)
        #expect(k.effectiveOptions(both, unlocked: allPro, subscriptionEnabled: false, flagOn: { _ in false }) == .standard)
    }

    @Test("settings a kind doesn't support are dropped")
    func perKind() {
        #expect(HomeScreenWidgetKind.sleep.effectiveOptions(both, unlocked: nil, subscriptionEnabled: false, flagOn: on)
                == HomeWidgetOptions(showsRemaining: false, hidesTrend: true))
        #expect(HomeScreenWidgetKind.streak.effectiveOptions(both, unlocked: nil, subscriptionEnabled: false, flagOn: on)
                == .standard)
        #expect(Set(HomeScreenWidgetKind.allCases.filter(\.hasSettings))
                == [.calories, .protein, .carbs, .fat, .water, .todayWorkouts, .sleep, .weight])
    }

    @Test("show what's left turns the reading into the remainder; locked it doesn't")
    func remaining() {
        let unlocked = HomeScreenWidgetKind.calories.content(
            snapshot: full(), at: now, unlocked: nil, subscriptionEnabled: false, flagOn: on, options: both)
        #expect(unlocked.reading?.value == 800)
        #expect(unlocked.reading?.caption == .remainingToday)
        let locked = HomeScreenWidgetKind.calories.content(
            snapshot: full(), at: now, unlocked: [], subscriptionEnabled: true, flagOn: on, options: both)
        #expect(locked.reading?.value == 1200)
    }
}

@Suite("Home Screen widgets: footprint")
struct HomeScreenFootprintTests {
    @Test("the weight trend keeps one point per day, however often someone weighs in")
    func onePointPerDay() {
        let weights = (0..<90).map { i in
            Fixture.bodyWeight(id: "\(i)", recordedAt: at(2026, 9, 1, 6).addingTimeInterval(Double(i) * 8 * 3600),
                               kg: 80 - Double(i) * 0.01)
        }
        let trend = WidgetSnapshotBuilder.weightTrend(weights, now: now) ?? []
        #expect(trend.count <= WidgetSnapshotBuilder.weightTrendDays + 1)
        #expect(Set(trend.map { LocalDate($0.date) }).count == trend.count)
        #expect(trend.map(\.date) == trend.map(\.date).sorted())
    }

    @Test("a timeline's snapshots come from one read, each resolved for its moment")
    func timelineRead() {
        let d = TestDefaults.make()
        WidgetSnapshotStore.save(full(), defaults: d)
        WidgetActionQueue(defaults: d).append(.addWater(at: now))
        let dates = [now, at(2026, 10, 1, 0)]
        let resolved = WidgetSnapshotStore.loadResolved(at: dates, defaults: d)
        #expect(resolved.map { $0?.waterGlasses } == dates.map { WidgetSnapshotStore.loadResolved(at: $0, defaults: d)?.waterGlasses })
        #expect(resolved[0]?.waterGlasses == 4 && resolved[1]?.waterGlasses == 0)
    }

    @Test("a full snapshot stays a few kilobytes")
    func small() throws {
        var s = full()
        s.weightTrend = (0..<31).map { WidgetWeightPoint(date: now.addingTimeInterval(Double($0) * 86_400), kg: 80) }
        s.nextEvents = (0..<WidgetSnapshotBuilder.maxEvents).map {
            WidgetEvent(id: "e\($0)|2026-09-30", title: String(repeating: "x", count: 40), type: "meal", scheduledAt: now)
        }
        #expect(try JSONEncoder().encode(s).count < 8_000)
    }
}

@Suite("Home Screen widgets: Smart Stack relevance")
struct HomeScreenRelevanceTests {
    private let on: (ProFeature) -> Bool = { _ in true }

    private func relevance(_ kind: HomeScreenWidgetKind, _ s: WidgetSnapshot, at time: Date) -> HomeWidgetRelevance? {
        let content = kind.content(snapshot: s, at: time, unlocked: nil, subscriptionEnabled: false, flagOn: on)
        return kind.relevance(content: content, snapshot: s, at: time)
    }

    @Test("the fast timer rises while a fast runs, until its goal")
    func fast() {
        var s = full()
        #expect(relevance(.fastTimer, s, at: now) == nil)
        s.fasting = WidgetFasting(active: .init(startedAt: at(2026, 9, 30, 8), targetMinutes: 960), nextTargetMinutes: 960)
        let r = relevance(.fastTimer, s, at: now)
        #expect(r?.score == 0.9)
        #expect(r?.duration == at(2026, 10, 1, 0).timeIntervalSince(now))
    }

    @Test("next workout rises from an hour before it starts")
    func workout() {
        let s = full()                                   // Legs at 18:00
        #expect(relevance(.nextWorkout, s, at: at(2026, 9, 30, 16, 30)) == nil)
        #expect(relevance(.nextWorkout, s, at: at(2026, 9, 30, 17, 15)) == HomeWidgetRelevance(score: 0.8, duration: 45 * 60))
        #expect(HomeScreenWidgetKind.nextWorkout.relevanceDates(snapshot: s, from: now) == [at(2026, 9, 30, 17)])
    }

    @Test("water rises in the afternoon while under goal, more the further behind")
    func water() {
        var s = full()                                   // 3 of 8
        #expect(relevance(.water, s, at: at(2026, 9, 30, 10)) == nil)
        let behind = relevance(.water, s, at: at(2026, 9, 30, 15))
        #expect(abs((behind?.score ?? 0) - (0.4 + 0.4 * Float(5) / Float(8))) < 0.0001)
        s.waterGlasses = 7
        #expect((relevance(.water, s, at: at(2026, 9, 30, 15))?.score ?? 0) < (behind?.score ?? 0))
        s.waterGlasses = 8
        #expect(relevance(.water, s, at: at(2026, 9, 30, 15)) == nil)
        #expect(relevance(.water, full(), at: at(2026, 9, 30, 22)) == nil)
        #expect(HomeScreenWidgetKind.water.relevanceDates(snapshot: s, from: now) == [at(2026, 9, 30, 13), at(2026, 9, 30, 21)])
    }

    @Test("other kinds, hidden or empty widgets have no opinion")
    func none() {
        #expect(relevance(.calories, full(), at: now) == nil)
        #expect(relevance(.water, full(hidden: []), at: now) == nil)   // noon: before the afternoon
        let hidden = HomeScreenWidgetKind.fastTimer.relevance(content: .hidden, snapshot: full(), at: now)
        #expect(hidden == nil)
    }
}

@Suite("Home Screen widgets: settings without Pro")
struct HomeScreenSettingsHintTests {
    private let both = HomeWidgetOptions(showsRemaining: true, hidesTrend: true)
    private let on: (ProFeature) -> Bool = { _ in true }

    @Test("set without Pro: the widget says so; with Pro, or nothing set, it doesn't")
    func hint() {
        let k = HomeScreenWidgetKind.calories
        #expect(k.settingsNeedPro(both, unlocked: [], subscriptionEnabled: true, flagOn: on))
        #expect(!k.settingsNeedPro(both, unlocked: ["customHome"], subscriptionEnabled: true, flagOn: on))
        #expect(!k.settingsNeedPro(.standard, unlocked: [], subscriptionEnabled: true, flagOn: on))
        // A setting the kind doesn't have can't need Pro.
        #expect(!HomeScreenWidgetKind.sleep.settingsNeedPro(
            HomeWidgetOptions(showsRemaining: true), unlocked: [], subscriptionEnabled: true, flagOn: on))
    }
}

@Suite("Controls")
struct WidgetControlsTests {
    private let on: (ProFeature) -> Bool = { _ in true }

    private func defaults(running: Bool) -> UserDefaults {
        let d = TestDefaults.make()
        let active = running ? WidgetFasting.Active(startedAt: at(2026, 9, 30, 8), targetMinutes: 960) : nil
        WidgetSnapshotStore.save(full(fasting: WidgetFasting(active: active, nextTargetMinutes: 960)), defaults: d)
        return d
    }

    @Test("the fast switch queues only a change")
    func setFast() {
        let idle = defaults(running: false)
        #expect(!WidgetIntentHandler.setFast(running: false, defaults: idle, at: now, enabled: true,
                                             subscriptionEnabled: false, flagOn: on))
        #expect(WidgetIntentHandler.setFast(running: true, defaults: idle, at: now, enabled: true,
                                            subscriptionEnabled: false, flagOn: on))
        #expect(WidgetActionQueue(defaults: idle).pending().map(\.kind) == [.startFast(targetMinutes: 960)])
        // Now running (the tap shows at once): switching on again does nothing, off stops it.
        #expect(!WidgetIntentHandler.setFast(running: true, defaults: idle, at: now, enabled: true,
                                             subscriptionEnabled: false, flagOn: on))
        #expect(WidgetIntentHandler.setFast(running: false, defaults: idle, at: now.addingTimeInterval(60),
                                            enabled: true, subscriptionEnabled: false, flagOn: on))
    }

    @Test("the fast switch does nothing without fasting")
    func setFastLocked() {
        let d = defaults(running: false)
        #expect(!WidgetIntentHandler.setFast(running: true, defaults: d, at: now, enabled: true,
                                             subscriptionEnabled: false, flagOn: { _ in false }))
        #expect(WidgetActionQueue(defaults: d).pending().isEmpty)
    }

    @Test("the extension's compilation conditions match ReleaseScope")
    func conditionsInStep() throws {
        // Tests/WellnessServicesTests/<this file> → repo root, four levels up from the package tests.
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let project = try String(contentsOf: root.appendingPathComponent("WellnessApp.xcodeproj/project.pbxproj"),
                                 encoding: .utf8)
        let flag = WidgetControlsGate.controls ? "YES" : "NO"
        // Both configurations (Debug, Release) of the extension.
        #expect(project.components(separatedBy: "WELLNESS_WIDGET_CONTROLS = \(flag);").count - 1 == 2,
                "set WELLNESS_WIDGET_CONTROLS = \(flag) on the widget extension (ReleaseScope.showsWidgetControls)")
        #expect(project.components(separatedBy: "$(WELLNESS_CONTROL_CONDITIONS_$(WELLNESS_WIDGET_CONTROLS))").count - 1 == 2)
        if WidgetControlsGate.controls {
            // The fast control rides along only with Pro fasting.
            let conditions = project.components(separatedBy: "WELLNESS_CONTROL_CONDITIONS_YES = ").dropFirst()
                .map { String($0.prefix { $0 != ";" }) }
            #expect(conditions.allSatisfy { $0.contains("WELLNESS_FAST_CONTROL") == WidgetControlsGate.fastControl },
                    "drop WELLNESS_FAST_CONTROL from WELLNESS_CONTROL_CONDITIONS_YES while proFasting is off")
        }
    }
}

@Suite("Home Screen widgets: combined nutrition")
struct HomeScreenNutritionTests {
    private let on: (ProFeature) -> Bool = { _ in true }

    @Test("the four readings are the in-app combined card's")
    func sameAsInApp() {
        let s = full()
        let content = HomeScreenWidgetKind.nutrition.content(
            snapshot: s, family: .medium, at: now, unlocked: [], subscriptionEnabled: true, flagOn: on)
        #expect(content == .nutrition(HomeNutritionReading.make(HomeWidgetInputs(snapshot: s, now: now))))
        #expect(content.reading == nil)
    }

    @Test("medium and large only, never the Lock Screen")
    func families() {
        #expect(HomeScreenWidgetGate.families(.nutrition, enabled: true, unlocked: [], subscriptionEnabled: true,
                                              flagOn: on) == [.medium, .large])
        #expect(HomeScreenWidgetKind.nutrition.deepLink == .meals)
        #expect(!HomeScreenWidgetKind.nutrition.hasSettings)
    }

    @Test("meals turned off hides it")
    func hidden() {
        let content = HomeScreenWidgetKind.nutrition.content(
            snapshot: full(hidden: [.meals]), family: .medium, at: now, unlocked: [], subscriptionEnabled: true, flagOn: on)
        #expect(content == .hidden)
    }
}

@Suite("Watch glance")
struct WatchGlanceTests {
    private let cal = Calendar.wellnessGregorian

    @Test("built from the widget snapshot: calories, water, fast, next workout")
    func fromSnapshot() {
        var s = full(fasting: WidgetFasting(active: .init(startedAt: at(2026, 9, 30, 8), targetMinutes: 960),
                                            nextTargetMinutes: 960))
        s.waterGlasses = 3; s.waterGoal = 8
        let g = WatchGlance(snapshot: s, now: now)
        #expect(g.kcal == 1200 && g.kcalGoal == 2000)
        #expect(g.water == 3 && g.waterGoal == 8)
        #expect(g.fastStartedAt == at(2026, 9, 30, 8) && g.fastTargetEnd == at(2026, 10, 1, 0))
        #expect(g.nextWorkoutTitle == "Legs" && g.nextWorkoutAt == at(2026, 9, 30, 18))
        #expect(WatchGlance.decode(g.encoded() ?? Data()) == g)
    }

    @Test("hidden areas show nothing on the Watch either")
    func hidden() {
        let g = WatchGlance(snapshot: full(hidden: [.meals, .workouts]), now: now)
        #expect(g.kcal == 0 && g.kcalGoal == 0 && g.nextWorkoutTitle == nil)
    }

    @Test("a new day zeroes the counts; a started workout is no longer next; the fast runs on")
    func resolved() {
        let g = WatchGlance(kcal: 900, kcalGoal: 2000, water: 5, waterGoal: 8,
                            fastStartedAt: at(2026, 9, 30, 20), fastTargetMinutes: 960,
                            nextWorkoutTitle: "Legs", nextWorkoutAt: at(2026, 9, 30, 18), updatedAt: now)
        let late = g.resolved(at: at(2026, 9, 30, 19), calendar: cal)
        #expect(late.kcal == 900 && late.nextWorkoutTitle == nil)
        let tomorrow = g.resolved(at: at(2026, 10, 1, 7), calendar: cal)
        #expect(tomorrow.kcal == 0 && tomorrow.water == 0 && tomorrow.fastStartedAt == at(2026, 9, 30, 20))
        #expect(g.timelineDates(from: now, calendar: cal) == [now, at(2026, 9, 30, 18), at(2026, 10, 1, 0)])
    }
}

@Suite("Widget VoiceOver labels")
struct WidgetSpeechTests {
    private let he = Locale(identifier: "he_IL")
    private let en = Locale(identifier: "en_US")
    private let tz = TimeZone(identifier: "Asia/Jerusalem")!

    @Test("value with goal and unit, in Hebrew and English")
    func values() {
        #expect(WidgetSpeech.value(1200, goal: 2670, unit: .calories, locale: he) == "1,200 מתוך 2,670 קלוריות")
        #expect(WidgetSpeech.value(1200, goal: 2670, unit: .calories, locale: en) == "1,200 of 2,670 calories")
        #expect(WidgetSpeech.value(90, goal: 150, unit: .protein, locale: he) == "90 מתוך 150 גרם חלבון")
        #expect(WidgetSpeech.value(5, goal: 8, unit: .waterGlasses, locale: he) == "5 מתוך 8 כוסות מים")
        #expect(WidgetSpeech.value(74.2, unit: .kg, decimals: 1, locale: he) == "74.2 ק״ג")
        #expect(WidgetSpeech.value(4, unit: .streakDays, locale: en) == "4 days in a row")
        #expect(WidgetSpeech.value(7, goal: 0, unit: .plain, locale: en) == "7")
    }

    @Test("moments are read as times, so a live clock's label never goes stale")
    func moments() {
        let start = at(2026, 9, 30, 8), end = at(2026, 10, 1, 0)
        let fast = WidgetSpeech.fasting(since: start, goalAt: end, locale: he, timeZone: tz)
        #expect(fast.hasPrefix("צום מ־") && fast.contains(", היעד ב־"))
        #expect(WidgetSpeech.fasting(since: start, goalAt: nil, locale: en, timeZone: tz).hasPrefix("Fasting since "))
        #expect(WidgetSpeech.workout(exercise: "סקוואט", set: 2, of: 4, restUntil: nil, locale: he) == "סקוואט, סט 2 מתוך 4")
        #expect(WidgetSpeech.workout(exercise: "Squat", set: 2, of: 4, restUntil: start, locale: en, timeZone: tz)
                .hasPrefix("Squat, set 2 of 4, resting until "))
        #expect(WidgetSpeech.nextWorkout(nil, at: nil, locale: he) == "אין אימון מתוכנן")
        #expect(WidgetSpeech.nextWorkout("רגליים", at: start, locale: he, timeZone: tz).hasPrefix("האימון הבא: רגליים ב־"))
        #expect(WidgetSpeech.sleeping(since: start, locale: en, timeZone: tz).hasPrefix("Sleeping since "))
    }

    @Test("every Lock Screen kind's reading gets a phrase with its goal")
    func lockScreenKinds() {
        let s = full()
        let on: (ProFeature) -> Bool = { _ in true }
        func label(_ kind: HomeScreenWidgetKind, _ snap: WidgetSnapshot = full()) -> String? {
            kind.content(snapshot: snap, at: now, unlocked: nil, subscriptionEnabled: false, flagOn: on).reading
                .flatMap { kind.spokenLabel($0, locale: he, timeZone: tz) }
        }
        #expect(label(.calories) == "1,200 מתוך 2,000 קלוריות")
        #expect(label(.protein) == "90 מתוך 150 גרם חלבון")
        #expect(label(.streak) == "4 ימים ברצף")
        #expect(label(.nextWorkout)?.hasPrefix("האימון הבא: Legs ב־") == true)
        var fasting = s
        fasting.fasting = WidgetFasting(active: .init(startedAt: at(2026, 9, 30, 8), targetMinutes: 960), nextTargetMinutes: 960)
        #expect(label(.fastTimer, fasting)?.hasPrefix("צום מ־") == true)
        // Every Lock Screen kind says something with a full snapshot.
        for kind in HomeScreenWidgetKind.allCases where kind.onLockScreen {
            #expect(label(kind, fasting) != nil, "\(kind)")
        }
    }
}

@Suite("Watch delivery budget")
struct WatchDeliveryTests {
    private let base = WatchGlance(kcal: 900, kcalGoal: 2000, water: 3, waterGoal: 8, updatedAt: now)

    private func plan(_ g: WatchGlance, last: WatchGlance?, lastAt: Date? = nil, reachable: Bool = false,
                      enabled: Bool = true, remaining: Int = 50) -> WatchDeliveryPlan {
        WatchDelivery.plan(g, lastSent: last, lastComplicationAt: lastAt, now: now, reachable: reachable,
                           complicationEnabled: enabled, remainingTransfers: remaining)
    }

    @Test("nothing new: nothing sent; only the time changed counts as nothing")
    func unchanged() {
        var later = base; later.updatedAt = now + 600
        #expect(plan(later, last: base) == WatchDeliveryPlan(context: false, complication: false))
    }

    @Test("a change always updates the context; the complication only when unreachable and on the face")
    func change() {
        var more = base; more.kcal = 1200
        #expect(plan(more, last: base) == WatchDeliveryPlan(context: true, complication: true))
        #expect(plan(more, last: base, reachable: true).complication == false)
        #expect(plan(more, last: base, enabled: false).complication == false)
    }

    @Test("the budget: every 30 minutes at most, the last few kept for the fast")
    func budget() {
        var more = base; more.kcal = 1200
        #expect(!plan(more, last: base, lastAt: now - 10 * 60).complication)
        #expect(plan(more, last: base, lastAt: now - 31 * 60).complication)
        #expect(!plan(more, last: base, remaining: WatchDelivery.reserve).complication)
        var fasting = base; fasting.fastStartedAt = now; fasting.fastTargetMinutes = 960
        #expect(plan(fasting, last: base, lastAt: now - 60, remaining: 2).complication)
        #expect(!plan(fasting, last: base, remaining: 0).complication)
    }
}

@Suite("Watch app gate")
struct WatchAppGateTests {
    @Test("the shipped build doesn't embed the Watch app, and the embed phase reads the flag's line")
    func gate() throws {
        #expect(ReleaseScope.showsWatchApp == false)
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let project = try String(contentsOf: root.appendingPathComponent("WellnessApp.xcodeproj/project.pbxproj"),
                                 encoding: .utf8)
        let scope = try String(contentsOf: root.appendingPathComponent(
            "Packages/WellnessKit/Sources/WellnessServices/ReleaseScope.swift"), encoding: .utf8)
        #expect(project.contains("grep -q \\\"static let showsWatchApp = true\\\""))
        #expect(scope.contains("public static let showsWatchApp = false"))
        // No Copy Files phase ships it unconditionally.
        #expect(!project.contains("WellnessWatch.app in Embed"))
    }
}

/// 2026 in Israel: clocks go forward Fri 27 March 02:00 → 03:00 (a 23-hour day) and back
/// Sun 25 October 02:00 → 01:00 (a 25-hour day).
@Suite("Widgets across midnight and DST (Asia/Jerusalem)")
struct WidgetMidnightDSTTests {
    private let tz = TimeZone(identifier: "Asia/Jerusalem")!
    private var cal: Calendar { var c = Calendar.wellnessGregorian; c.timeZone = tz; return c }
    private func j(_ m: Int, _ d: Int, _ h: Int, _ min: Int = 0) -> Date { at(2026, m, d, h, min, zone: tz) }

    /// The evenings before each DST change, and the change days themselves.
    private var evenings: [(m: Int, d: Int)] { [(3, 26), (3, 27), (10, 24), (10, 25)] }

    private func evening(_ m: Int, _ d: Int) -> WidgetSnapshot {
        var s = full()
        s.updatedAt = j(m, d, 23, 30)
        s.waterGlasses = 5; s.waterGoal = 8
        s.lastWorkoutDate = j(m, d, 20)
        s.workoutStreak = 4
        return s
    }

    @Test("calories and water reset exactly at local midnight; goals stay")
    func midnightReset() {
        for (m, d) in evenings {
            let s = evening(m, d)
            let midnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: j(m, d, 12)))!
            #expect(WidgetSnapshotStore.timelineDates(from: s.updatedAt, calendar: cal) == [s.updatedAt, midnight],
                    "\(m)/\(d)")
            let before = s.resolved(at: midnight.addingTimeInterval(-1), calendar: cal)
            #expect(before.todayKcal == 1200 && before.waterGlasses == 5, "\(m)/\(d)")
            let after = s.resolved(at: midnight, calendar: cal)
            #expect(after.todayKcal == 0 && after.waterGlasses == 0, "\(m)/\(d)")
            #expect(after.kcalGoal == s.kcalGoal && after.waterGoal == 8, "\(m)/\(d)")
        }
    }

    @Test("a DST day is 23 or 25 hours long, and the timeline's next entry is still its midnight")
    func dstDayLength() {
        let spring = WidgetSnapshotStore.timelineDates(from: j(3, 27, 0, 30), calendar: cal)
        #expect(spring[1] == j(3, 28, 0) && spring[1].timeIntervalSince(j(3, 27, 0)) == 23 * 3600)
        let autumn = WidgetSnapshotStore.timelineDates(from: j(10, 25, 0, 30), calendar: cal)
        #expect(autumn[1] == j(10, 26, 0) && autumn[1].timeIntervalSince(j(10, 25, 0)) == 25 * 3600)
    }

    @Test("the streak lives through the next day and ends at the midnight after")
    func streakRolls() {
        for (m, d) in evenings {
            let s = evening(m, d)
            let nextDay = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: j(m, d, 12)))!
            let dayAfter = cal.date(byAdding: .day, value: 2, to: cal.startOfDay(for: j(m, d, 12)))!
            #expect(s.resolved(at: nextDay.addingTimeInterval(22 * 3600), calendar: cal).workoutStreak == 4, "\(m)/\(d)")
            #expect(s.resolved(at: dayAfter.addingTimeInterval(-1), calendar: cal).workoutStreak == 4, "\(m)/\(d)")
            #expect(s.resolved(at: dayAfter, calendar: cal).workoutStreak == 0, "\(m)/\(d)")
        }
    }

    @Test("the water afternoon is 13:00–21:00 on the clock, DST days included")
    func waterWindow() {
        for (m, d) in [(3, 27), (10, 25), (6, 15)] {
            #expect(HomeScreenWidgetKind.water.relevanceDates(snapshot: full(), from: j(m, d, 9), calendar: cal)
                    == [j(m, d, 13), j(m, d, 21)], "\(m)/\(d)")
        }
    }

    @Test("the Watch resets at its midnight too")
    func watch() {
        let g = WatchGlance(kcal: 900, kcalGoal: 2000, water: 4, waterGoal: 8, updatedAt: j(10, 24, 22))
        #expect(g.timelineDates(from: j(10, 24, 22), calendar: cal).contains(j(10, 25, 0)))
        #expect(g.resolved(at: j(10, 25, 0, 30), calendar: cal).kcal == 0)
        #expect(g.resolved(at: j(10, 24, 23, 59), calendar: cal).kcal == 900)
    }
}

@Suite("Stale snapshot")
struct StaleSnapshotTests {
    private let on: (ProFeature) -> Bool = { _ in true }

    private func stale(_ kind: HomeScreenWidgetKind, written: Date, at time: Date) -> Bool {
        var s = full(fasting: WidgetFasting(active: .init(startedAt: written, targetMinutes: 960), nextTargetMinutes: 960))
        s.updatedAt = written
        let resolved = s.resolved(at: time)
        let content = kind.content(snapshot: resolved, family: .medium, at: time, unlocked: nil,
                                   subscriptionEnabled: false, flagOn: on)
        return kind.isStale(content, snapshot: resolved, at: time)
    }

    @Test("today's numbers say so after 6 hours without the app")
    func sixHours() {
        let written = at(2026, 9, 30, 8)
        #expect(!stale(.calories, written: written, at: at(2026, 9, 30, 13, 59)))
        #expect(stale(.calories, written: written, at: at(2026, 9, 30, 14)))
        #expect(stale(.water, written: written, at: at(2026, 9, 30, 20)))
        #expect(stale(.nutrition, written: written, at: at(2026, 9, 30, 20)))
        #expect(full().staleAt == now.addingTimeInterval(6 * 3600))
    }

    @Test("clocks and plans stay right on their own: no hint")
    func liveKinds() {
        let written = at(2026, 9, 30, 8)
        for kind in [HomeScreenWidgetKind.fastTimer, .nextWorkout, .todaySchedule, .streak, .quickLog] {
            #expect(!stale(kind, written: written, at: at(2026, 9, 30, 20)), "\(kind)")
        }
    }

    @Test("the Watch uses the same 6 hours and gets an entry when it turns")
    func watch() {
        let g = WatchGlance(kcal: 900, kcalGoal: 2000, updatedAt: at(2026, 9, 30, 8))
        #expect(!g.isStale(at: at(2026, 9, 30, 13)) && g.isStale(at: at(2026, 9, 30, 14)))
        #expect(g.timelineDates(from: at(2026, 9, 30, 9), calendar: .wellnessGregorian).contains(at(2026, 9, 30, 14)))
    }
}

@Suite("Favourite meals")
struct FavoriteMealsTests {
    private let foods = ["oats": Fixture.food(id: "oats", unit: "100g", kcal: 380, protein: 13, carbs: 60, fat: 7)]

    private func template(_ id: String, _ name: String, favorite: Bool = false, updated: Date = now,
                          origin: TemplateOrigin = .user, food: String = "oats") -> MealTemplate {
        Fixture.mealTemplate(id: id, name: name, origin: origin, isFavorite: favorite, updatedAt: updated,
                             items: [Fixture.mealTemplateItem(id: "\(id)-i", templateId: id, foodId: food, amount: 1)])
    }

    @Test("favourites first, then the most logged; recipes, never-used and food-less templates left out; at most 4")
    func ranking() {
        let templates = [
            template("a", "Toast"), template("b", "Oats bowl", favorite: true), template("c", "Salad"),
            template("d", "Shake", favorite: true, origin: .recipe), template("e", "Ghost", favorite: true, food: "none"),
            template("f", "Never"), template("g", "Wrap"), template("h", "Soup"), template("i", "Pasta"),
        ]
        let meals = ["Salad", "Salad", "Toast", "Wrap", "Soup", "Pasta"].enumerated().map {
            Fixture.meal(id: "m\($0.offset)", name: $0.element)
        }
        let picked = WidgetSnapshotBuilder.favoriteMeals(templates, meals: meals, foods: foods)
        #expect(picked.map(\.id).prefix(2) == ["b", "c"])
        #expect(picked.count == WidgetSnapshotBuilder.maxFavoriteMeals)
        #expect(!picked.contains { ["d", "e", "f"].contains($0.id) })
        #expect(picked[0] == WidgetFavoriteMeal(id: "b", name: "Oats bowl", kcal: 380, protein: 13, carbs: 60, fat: 7))
    }

    @Test("a meal renamed after logging still counts for its template, by the recorded link")
    func linkedCounts() {
        let templates = [template("a", "Toast"), template("c", "Salad")]
        // Two Toast meals renamed by the user, one Salad by name (logged before links).
        let meals = [Fixture.meal(id: "m1", name: "My toast"), Fixture.meal(id: "m2", name: "Toast!"),
                     Fixture.meal(id: "m3", name: "Salad")]
        let links = ["m1": "a", "m2": "a"]
        #expect(WidgetSnapshotBuilder.favoriteMeals(templates, meals: meals, foods: foods, links: links).map(\.id)
            == ["a", "c"])
        // Without links only the name matches count: Salad alone.
        #expect(WidgetSnapshotBuilder.favoriteMeals(templates, meals: meals, foods: foods).map(\.id) == ["c"])
        // A linked meal never also counts by name for another template of that name.
        let renamedToSalad = [Fixture.meal(id: "m1", name: "Salad")]
        #expect(WidgetSnapshotBuilder.favoriteMeals(templates, meals: renamedToSalad, foods: foods,
                                                    links: ["m1": "a"]).map(\.id) == ["a"])
    }

    @Test("links are kept in the App Group and pruned after two weeks")
    func linksStore() {
        let d = TestDefaults.make()
        let links = MealTemplateLinks(defaults: d)
        links.record(mealId: "old", templateId: "a", day: 20260901, today: 20260901)
        links.record(mealId: "new", templateId: "b", day: 20260930, today: 20260930)
        #expect(links.templateIds() == ["new": "b"])
        links.record(mealId: "m", templateId: "c", day: 20260930, today: 20260930)
        #expect(MealTemplateLinks(defaults: d).templateIds() == ["new": "b", "m": "c"])
        #expect(MealTemplateLinks.daysBetween(20260325, 20260330) == 5)   // across the DST change
    }

    @Test("the snapshot carries them through encode / decode; hidden meals drop them")
    func snapshot() throws {
        var s = full()
        s.favoriteMeals = [WidgetFavoriteMeal(id: "b", name: "Oats bowl", kcal: 380, protein: 13, carbs: 60, fat: 7)]
        let back = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(s))
        #expect(back.favoriteMeals == s.favoriteMeals)
        // Older snapshots (no field) still decode.
        var old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(full())) as! [String: Any]
        old.removeValue(forKey: "favoriteMeals")
        #expect(try JSONDecoder().decode(WidgetSnapshot.self, from: JSONSerialization.data(withJSONObject: old))
            .favoriteMeals == nil)
        #expect(AreaChoices(hidden: [.meals]).apply(to: s).favoriteMeals == nil)
    }

    @Test("a tap adds the meal to today's totals at once, only on a snapshot written before it")
    func optimistic() {
        let d = TestDefaults.make()
        var s = full()                                   // 1200 kcal, written at `now`
        s.favoriteMeals = [WidgetFavoriteMeal(id: "b", name: "Oats bowl", kcal: 380, protein: 13, carbs: 60, fat: 7)]
        WidgetSnapshotStore.save(s, defaults: d)
        #expect(WidgetIntentHandler.logFavoriteMeal(id: "b", defaults: d, at: now + 60, enabled: true))
        let shown = WidgetSnapshotStore.loadResolved(at: now + 120, defaults: d)
        #expect(shown?.todayKcal == 1580 && shown?.todayProtein == 103)
        // The app logged it and wrote a newer snapshot (1580): not counted again.
        var written = s; written.todayKcal = 1580; written.updatedAt = now + 300
        let actions = WidgetActionQueue(defaults: d).pending()
        #expect(WidgetActionQueue.apply(actions, to: written, at: now + 400).todayKcal == 1580)
        // Yesterday's tap doesn't count today.
        #expect(WidgetActionQueue.apply(actions, to: s, at: at(2026, 10, 1, 9)).todayKcal == 1200)
    }

    @Test("not logged: feature off, meals hidden, or no longer a favourite")
    func refused() {
        let d = TestDefaults.make()
        var s = full(hidden: [.meals])
        s.favoriteMeals = [WidgetFavoriteMeal(id: "b", name: "Oats bowl", kcal: 380)]
        WidgetSnapshotStore.save(s, defaults: d)
        #expect(!WidgetIntentHandler.logFavoriteMeal(id: "b", defaults: d, at: now, enabled: true))
        s.hiddenAreas = nil
        WidgetSnapshotStore.save(s, defaults: d)
        #expect(!WidgetIntentHandler.logFavoriteMeal(id: "b", defaults: d, at: now, enabled: false))
        #expect(!WidgetIntentHandler.logFavoriteMeal(id: "zzz", defaults: d, at: now, enabled: true))
        #expect(WidgetActionQueue(defaults: d).pending().isEmpty)
    }
}

@Suite("StandBy Today summary")
struct StandBySummaryTests {
    private func snapshot() -> WidgetSnapshot {
        var s = full()
        s.waterGlasses = 3; s.waterGoal = 8
        s.fasting = WidgetFasting(active: .init(startedAt: now - 3600, targetMinutes: 960), nextTargetMinutes: 960)
        s.nextWorkouts = [WidgetEvent(id: "past", title: "Run", type: "workout", scheduledAt: now - 600),
                          WidgetEvent(id: "legs", title: "Legs", type: "workout", scheduledAt: at(2026, 9, 30, 18)),
                          WidgetEvent(id: "tmrw", title: "Arms", type: "workout", scheduledAt: at(2026, 10, 1, 8))]
        return s
    }

    @Test("calories, water, the running fast and today's next workout")
    func full_() {
        let s = StandBySummary(snapshot: snapshot(), at: now, fastingUnlocked: true)
        #expect(s.calories == .init(kcal: 1200, goal: 2000))
        #expect(s.water == .init(glasses: 3, goal: 8))
        #expect(s.fast == .init(startedAt: now - 3600, targetEnd: now - 3600 + 960 * 60))
        #expect(s.workout == .init(title: "Legs", at: at(2026, 9, 30, 18)))
    }

    @Test("hidden areas, water off, fasting locked, no fast and no workout left today drop their rows")
    func dropped() {
        var snap = snapshot()
        snap.hiddenAreas = [AppArea.meals.rawValue, AppArea.workouts.rawValue]
        snap.waterGoal = nil
        var s = StandBySummary(snapshot: snap, at: now, fastingUnlocked: false)
        #expect(s.isEmpty)
        snap = snapshot(); snap.fasting?.active = nil
        s = StandBySummary(snapshot: snap, at: at(2026, 9, 30, 19), fastingUnlocked: true)
        #expect(s.fast == nil && s.workout == nil && s.calories != nil)
    }
}

@Suite("Widget gallery: what a build exposes")
struct WidgetGalleryTests {
    private let off: (ProFeature) -> Bool = { _ in false }

    @Test("every flag at its default: exactly the widgets that shipped before F6")
    func flagsOff() {
        let offered = WidgetGallery.offered(homeEditor: false, customHome: false, unlocked: nil,
                                            subscriptionEnabled: false, flagOn: off)
        #expect(offered == [
            "TodayWidget": [.small, .medium],
            "NextUpWidget": [.medium],
            "WeekWidget": [.large],
            "StreakWidget": [.small],
            "LockScreenCalorie": [.circular],
            "LockScreenNextEvent": [.rectangular],
            "LockScreenStreak": [.inline],
        ])
        // While the build's flags are the defaults, the extension's own call agrees.
        if !ReleaseScope.showsHomeEditor && !ReleaseScope.proCustomHome {
            let d = TestDefaults.make()
            #expect(WidgetGallery.allKinds.filter { !WidgetGallery.families($0, defaults: d).isEmpty }
                == Set(WidgetGallery.preF6.keys))
        }
    }

    @Test("Home editor on: the Home kinds, favourite meals and StandBy join; replaced Lock Screen widgets leave")
    func editorOn() {
        let offered = WidgetGallery.offered(homeEditor: true, customHome: false, unlocked: nil,
                                            subscriptionEnabled: false, flagOn: off)
        #expect(offered["Home.favoriteMeals"] == [.medium, .large])
        #expect(offered["Home.todayStandBy"] == [.small, .medium])
        #expect(offered["Home.calories"] != nil && offered["Home.fastTimer"] == nil)   // fasting is Pro
        #expect(offered["LockScreenCalorie"] == nil && offered["LockScreenStreak"] == nil)
        #expect(offered["TodayWidget"] != nil && offered["TodayCustomWidget"] == nil)
    }

    @Test("every widget kind in the extension is in the gallery list and reads its sizes from it")
    func extensionUsesGallery() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let dir = root.appendingPathComponent("Widgets")
        var kinds = Set<String>(), families = 0, fromGallery = 0
        for name in try FileManager.default.contentsOfDirectory(atPath: dir.path) where name.hasSuffix(".swift") {
            let source = try String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8)
            for line in source.split(separator: "\n") {
                if let r = line.range(of: #"let kind = "([A-Za-z.]+)""#, options: .regularExpression),
                   !line.contains("Control") {
                    kinds.insert(String(line[r].split(separator: "\"")[1]))
                }
                if line.contains(".supportedFamilies(") {
                    families += 1
                    if line.contains("galleryFamilies(") || line.contains("homeKindFamilies(") { fromGallery += 1 }
                }
            }
        }
        let controlsAndActivities: Set<String> = ["SleepLiveActivity", "WorkoutLiveActivity"]
        #expect(kinds.subtracting(controlsAndActivities).isSubset(of: WidgetGallery.allKinds),
                "add new widgets to WidgetGallery")
        #expect(families > 0 && families == fromGallery, "read supportedFamilies from WidgetGallery")
    }

    @Test("no fixed '…': every line-limited Text in the extension may shrink before it truncates")
    func extensionTextsShrink() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let dir = root.appendingPathComponent("Widgets")
        var limited = 0, offenders: [String] = []
        for name in try FileManager.default.contentsOfDirectory(atPath: dir.path) where name.hasSuffix(".swift") {
            let lines = try String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8)
                .components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            for (i, line) in lines.enumerated() where line.contains(".lineLimit(") && !line.hasPrefix("//") {
                limited += 1
                // The Text's modifier chain: this line and the contiguous ".modifier" lines around it.
                var chain = [line]
                var j = i + 1
                while j < lines.count, lines[j].hasPrefix(".") { chain.append(lines[j]); j += 1 }
                j = i - 1
                if line.hasPrefix(".") {
                    while j >= 0, lines[j].hasPrefix(".") { chain.append(lines[j]); j -= 1 }
                    if j >= 0 { chain.append(lines[j]) }
                }
                if !chain.contains(where: { $0.contains("minimumScaleFactor") }) { offenders.append("\(name):\(i + 1)") }
            }
        }
        // The extension's own layouts are in WellnessExtensionUI, pixel-audited there.
        #expect(limited >= 15)
        #expect(offenders.isEmpty, "add .minimumScaleFactor: \(offenders)")
    }

    @Test("reload budget: no reload-all or fixed 15-minute polling in the widgets, Watch or intents")
    func reloadBudgetScan() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let dirs = ["Widgets", "WellnessWatch", "WellnessWatchWidgets",
                    "Packages/WellnessKit/Sources/WellnessServices/AppIntents"]
        var offenders: [String] = [], providers = 0
        for dir in dirs {
            let url = root.appendingPathComponent(dir)
            for name in try FileManager.default.contentsOfDirectory(atPath: url.path) where name.hasSuffix(".swift") {
                let source = try String(contentsOf: url.appendingPathComponent(name), encoding: .utf8)
                for line in source.split(separator: "\n") where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                    if line.contains("reloadAllTimelines") || line.contains("reloadAllControls") {
                        offenders.append("\(name): \(line.trimmingCharacters(in: .whitespaces))")
                    }
                    if line.contains("policy: .after(") {
                        providers += 1
                        if !line.contains("WidgetTimelinePolicy.refreshDate") { offenders.append("\(name): fixed refresh") }
                    }
                }
            }
        }
        #expect(offenders.isEmpty, "reload only the changed kinds (WidgetReloader / WidgetReloadPlan):\n\(offenders.joined(separator: "\n"))")
        #expect(providers >= 8)
    }

    @Test("every widget caps Dynamic Type at the size the overflow test checks (xxxLarge)")
    func widgetsCapTextSize() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let dir = root.appendingPathComponent("Widgets")
        var backgrounds = 0, capped = 0, capDefinition = ""
        for name in try FileManager.default.contentsOfDirectory(atPath: dir.path) where name.hasSuffix(".swift") {
            let lines = try String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8)
                .split(separator: "\n", omittingEmptySubsequences: false)
            for (i, line) in lines.enumerated() {
                if line.contains(".containerBackground(") {
                    backgrounds += 1
                    if i > 0, lines[i - 1].contains(".widgetTypeCap()") { capped += 1 }
                }
                if line.contains("static let largest = DynamicTypeSize.") { capDefinition = String(line) }
            }
        }
        #expect(backgrounds > 0 && capped == backgrounds, "cap every widget: .widgetTypeCap() before .containerBackground")
        // Raise it only with HomeWidgetOverflowTests passing at the new size.
        #expect(capDefinition.hasSuffix("DynamicTypeSize.xxxLarge"))
    }
}

@Suite("Ship-readiness: old and damaged data")
struct WidgetDataRobustnessTests {
    @Test("a snapshot missing fields (an older app's) still loads; a missing date reads as stale")
    func oldSnapshot() throws {
        let data = Data(#"{"todayKcal": 900, "kcalGoal": 2000, "nextEvents": [], "insight": 7}"#.utf8)
        let s = try JSONDecoder().decode(WidgetSnapshot.self, from: data)
        #expect(s.todayKcal == 900 && s.kcalGoal == 2000 && s.todayCarbs == 0)
        #expect(s.insight == nil && s.weekAdherence.isEmpty && s.favoriteMeals == nil)
        #expect(s.isStale(at: now))
        // Through the store too.
        let d = TestDefaults.make()
        d.set(data, forKey: "widget_snapshot")
        #expect(WidgetSnapshotStore.load(defaults: d)?.kcalGoal == 2000)
        // A favourite without its macros still reads.
        let fav = try JSONDecoder().decode(WidgetFavoriteMeal.self, from: Data(#"{"id":"a","name":"Oats","kcal":300}"#.utf8))
        #expect(fav == WidgetFavoriteMeal(id: "a", name: "Oats", kcal: 300))
    }

    @Test("a full snapshot round-trips unchanged")
    func roundTrip() throws {
        var s = full()
        s.favoriteMeals = [WidgetFavoriteMeal(id: "b", name: "Oats bowl", kcal: 380, protein: 13, carbs: 60, fat: 7)]
        #expect(try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(s)) == s)
    }

    @Test("an unreadable tap is dropped from the App Group; readable ones stay")
    func unreadableTap() {
        let d = TestDefaults.make()
        let queue = WidgetActionQueue(defaults: d)
        queue.append(.addWater(at: now))
        d.set(Data("not json".utf8), forKey: "widget_action.broken")
        d.set(Data(#"{"id":"x","kind":{"futureKind":{}},"day":"2026-09-30","at":0}"#.utf8), forKey: "widget_action.future")
        #expect(queue.pending().count == 1)
        #expect(d.object(forKey: "widget_action.broken") == nil && d.object(forKey: "widget_action.future") == nil)
    }

    @Test("a Watch glance from another iPhone version still reads")
    func watchGlance() throws {
        let g = try #require(WatchGlance.decode(Data(#"{"kcal": 500, "extra": true}"#.utf8)))
        #expect(g.kcal == 500 && g.kcalGoal == 0 && g.water == nil && g.isStale(at: now))
        let full = WatchGlance(kcal: 1, kcalGoal: 2, water: 3, waterGoal: 8, updatedAt: now)
        #expect(WatchGlance.decode(try #require(full.encoded())) == full)
    }
}

@Suite("Watch actions: the Watch's queue")
struct WatchActionQueueTests {
    private let cal = Calendar.wellnessGregorian
    private func glance(applied: [String]? = nil) -> WatchGlance {
        WatchGlance(kcal: 1200, kcalGoal: 2000, water: 3, waterGoal: 8, updatedAt: now,
                    fastNextTargetMinutes: 960, applied: applied)
    }

    @Test("taps lay on top of the glance at once: a glass, a meal, a fast started then stopped")
    func optimistic() {
        let start = WatchAction(kind: .startFast, at: now + 60)
        var g = glance().applying([WatchAction(kind: .addWater, at: now + 10),
                                   WatchAction(kind: .logMeal(templateId: "b", kcal: 380), at: now + 20),
                                   start], at: now + 120, calendar: cal)
        #expect(g.water == 4 && g.kcal == 1580)
        #expect(g.fastStartedAt == now + 60 && g.fastTargetMinutes == 960)
        g = g.applying([WatchAction(kind: .stopFast, at: now + 200)], at: now + 300, calendar: cal)
        #expect(g.fastStartedAt == nil)
        // No fasting on the iPhone: start does nothing; yesterday's glass doesn't count today.
        var noFast = glance(); noFast.fastNextTargetMinutes = nil
        #expect(noFast.applying([start], at: now + 120, calendar: cal).fastStartedAt == nil)
        #expect(glance().applying([WatchAction(kind: .addWater, at: now)], at: at(2026, 10, 1, 9),
                                  calendar: cal).water == 3)
    }

    @Test("a tap the glance lists as written isn't counted again; the queue lets it go")
    func settle() {
        let d = TestDefaults.make()
        let queue = WatchActionQueue(defaults: d)
        let tap = WatchAction(kind: .addWater, at: now)
        queue.append(tap); queue.append(tap)                       // a double tap of the same send
        #expect(queue.pending().count == 1)
        let written = glance(applied: [tap.id])                    // the iPhone's 4 already includes it
        #expect(written.applying(queue.pending(), at: now, calendar: cal).water == 3)
        queue.settle(with: written, now: now)
        #expect(queue.pending().isEmpty)
    }

    @Test("a tap never confirmed is given up after a day")
    func expiry() {
        let d = TestDefaults.make()
        let queue = WatchActionQueue(defaults: d)
        queue.append(WatchAction(kind: .addWater, at: now))
        queue.settle(with: glance(), now: now + 3600)
        #expect(queue.pending().count == 1)
        queue.settle(with: glance(), now: now + WatchActionQueue.maxAge)
        #expect(queue.pending().isEmpty)
    }

    @Test("actions and the new glance fields go through the wire format")
    func wire() throws {
        let tap = WatchAction(kind: .logMeal(templateId: "b", kcal: 380), at: now)
        #expect(WatchAction.decode(try #require(tap.encoded())) == tap)
        var g = glance(applied: ["x"])
        g.favorites = [.init(id: "b", name: "Oats", kcal: 380)]; g.language = "he"
        #expect(WatchGlance.decode(try #require(g.encoded())) == g)
    }
}

@Suite("Watch actions: the iPhone's receiver")
struct WatchActionReceiverTests {
    private func defaults(_ edit: (inout WidgetSnapshot) -> Void = { _ in }) -> UserDefaults {
        let d = TestDefaults.make()
        var s = full()
        s.favoriteMeals = [WidgetFavoriteMeal(id: "b", name: "Oats bowl", kcal: 380, protein: 13, carbs: 60, fat: 7)]
        edit(&s)
        WidgetSnapshotStore.save(s, defaults: d)
        return d
    }

    @Test("a tap joins the widget queue under its own id, so the widgets count it too")
    func enqueue() {
        let d = defaults()
        let tap = WatchAction(kind: .logMeal(templateId: "b", kcal: 380), at: now + 60)
        #expect(WatchActionReceiver.enqueue(tap, defaults: d, enabled: true))
        let pending = WidgetActionQueue(defaults: d).pending()
        #expect(pending.map(\.id) == [tap.id])
        #expect(pending.first?.kind == .logMeal(templateId: "b", kcal: 380, protein: 13, carbs: 60, fat: 7))
        #expect(WidgetSnapshotStore.loadResolved(at: now + 120, defaults: d)?.todayKcal == 1580)
        #expect(WatchActionReceiver.enqueue(WatchAction(kind: .startFast, at: now), defaults: d, enabled: true))
        #expect(WidgetActionQueue(defaults: d).pending().first?.kind == .startFast(targetMinutes: 960))
    }

    @Test("replays: while queued it stays one tap; once written it's refused")
    func replays() {
        let d = defaults()
        let tap = WatchAction(kind: .addWater, at: now)
        #expect(WatchActionReceiver.enqueue(tap, defaults: d, enabled: true))
        #expect(WatchActionReceiver.enqueue(tap, defaults: d, enabled: true))   // message, then user info
        let queue = WidgetActionQueue(defaults: d)
        #expect(queue.pending().count == 1)
        queue.remove(ids: [tap.id])                                              // the app wrote it
        #expect(!WatchActionReceiver.enqueue(tap, defaults: d, enabled: true))
        #expect(queue.pending().isEmpty)
        #expect(WidgetActionLedger(defaults: d).recent() == [tap.id])
    }

    @Test("refused: Watch app off, no snapshot, or water / fasting / meals off here")
    func refused() {
        let water = WatchAction(kind: .addWater, at: now)
        #expect(!WatchActionReceiver.enqueue(water, defaults: defaults(), enabled: false))
        #expect(!WatchActionReceiver.enqueue(water, defaults: TestDefaults.make(), enabled: true))
        #expect(!WatchActionReceiver.enqueue(water, defaults: defaults { $0.waterGoal = nil }, enabled: true))
        #expect(!WatchActionReceiver.enqueue(WatchAction(kind: .stopFast, at: now),
                                             defaults: defaults { $0.fasting = nil }, enabled: true))
        #expect(!WatchActionReceiver.enqueue(WatchAction(kind: .logMeal(templateId: "b", kcal: 1), at: now),
                                             defaults: defaults { $0.hiddenAreas = ["meals"] }, enabled: true))
    }

    @Test("the glance carries the top 3 favourites, the next fast's target and the written ids")
    func glance() {
        var s = full()
        s.favoriteMeals = (1...4).map { WidgetFavoriteMeal(id: "m\($0)", name: "Meal \($0)", kcal: 100) }
        let g = WatchGlance(snapshot: s, now: now, applied: ["a"], language: "he")
        #expect(g.favorites?.map(\.id) == ["m1", "m2", "m3"])
        #expect(g.fastNextTargetMinutes == 960 && g.applied == ["a"] && g.language == "he")
        #expect(WatchGlance(snapshot: full(hidden: [.meals]), now: now).favorites == nil)
    }

    @Test("the ledger keeps the newest 200 ids")
    func ledgerCap() {
        let d = TestDefaults.make()
        let ledger = WidgetActionLedger(defaults: d)
        ledger.record((0..<250).map { String(format: "%03d", $0) })
        #expect(ledger.ids().count == WidgetActionLedger.capacity && ledger.ids().first == "050")
        #expect(ledger.recent().count == WidgetActionLedger.sentToWatch)
    }
}

@Suite("Watch glance: progress and the Watch's storage")
struct WatchGlanceStorageTests {
    @Test("rings: progress capped at full; no goal = empty calories ring, no water ring")
    func progress() {
        #expect(WatchGlance(kcal: 1000, kcalGoal: 2000, updatedAt: now).kcalProgress == 0.5)
        #expect(WatchGlance(kcal: 2600, kcalGoal: 2000, updatedAt: now).kcalProgress == 1)
        #expect(WatchGlance(kcal: 900, kcalGoal: 0, updatedAt: now).kcalProgress == 0)
        #expect(WatchGlance(kcal: 0, kcalGoal: 0, water: 10, waterGoal: 8, updatedAt: now).waterProgress == 1)
        #expect(WatchGlance(kcal: 0, kcalGoal: 0, water: 2, waterGoal: 0, updatedAt: now).waterProgress == nil)
        #expect(WatchGlance(kcal: 0, kcalGoal: 0, updatedAt: now).waterProgress == nil)
    }

    @Test("saved on the Watch, read back by the app and its complications with unwritten taps on top")
    func storage() {
        let d = TestDefaults.make()
        #expect(WatchGlance.load(defaults: d) == nil)
        #expect(WatchGlance.loadShown(at: now, calendar: .wellnessGregorian, defaults: d) == nil)
        let g = WatchGlance(kcal: 1200, kcalGoal: 2000, water: 3, waterGoal: 8, updatedAt: now)
        g.save(defaults: d)
        #expect(WatchGlance.load(defaults: d) == g)
        WatchActionQueue(defaults: d).append(WatchAction(kind: .addWater, at: now + 60))
        #expect(WatchGlance.loadShown(at: now + 120, calendar: .wellnessGregorian, defaults: d)?.water == 4)
    }
}

@Suite("Watch hardening")
struct WatchHardeningTests {
    @Test("send route: session not up → kept; no iPhone app → refused; reachable → message, else user info")
    func routes() {
        #expect(WatchSendRoute.route(activated: false, companionInstalled: false, reachable: false) == .keep)
        #expect(WatchSendRoute.route(activated: true, companionInstalled: false, reachable: true) == .refuse)
        #expect(WatchSendRoute.route(activated: true, companionInstalled: true, reachable: true) == .message)
        #expect(WatchSendRoute.route(activated: true, companionInstalled: true, reachable: false) == .userInfo)
    }

    @Test("reachability flips mid-send: the message and the fallback user info both arrive, one tap is written")
    func flipMidSend() {
        let d = TestDefaults.make()
        WidgetSnapshotStore.save(full(), defaults: d)
        let tap = WatchAction(kind: .addWater, at: now)
        #expect(WatchActionReceiver.enqueue(tap, defaults: d, enabled: true))    // the message
        #expect(WatchActionReceiver.enqueue(tap, defaults: d, enabled: true))    // its fallback, still queued
        let queue = WidgetActionQueue(defaults: d)
        #expect(queue.pending().count == 1)
        queue.remove(ids: [tap.id])
        #expect(!WatchActionReceiver.enqueue(tap, defaults: d, enabled: true))   // a late redelivery
    }

    @Test("an older glance never replaces a newer one; a newer or the first always does")
    func ordering() {
        let newer = WatchGlance(kcal: 900, kcalGoal: 2000, updatedAt: now)
        let older = WatchGlance(kcal: 500, kcalGoal: 2000, updatedAt: now - 600)
        #expect(older.replaces(nil) && newer.replaces(older))
        #expect(!older.replaces(newer))
        #expect(!newer.replaces(newer))
        // After an iPhone restore the phone's glance is built now: it replaces the Watch's
        // older one, and the 6-hour stale hint covers a Watch that hears nothing.
        let restored = WatchGlance(kcal: 0, kcalGoal: 2000, updatedAt: now + 3600)
        #expect(restored.replaces(newer))
        #expect(newer.isStale(at: now + WatchGlance.staleAfter))
    }

    @Test("a restore that loses the written-ids ledger: an old unconfirmed tap is given up on the Watch after a day")
    func restoreLosesLedger() {
        let d = TestDefaults.make()
        let queue = WatchActionQueue(defaults: d)
        queue.append(WatchAction(kind: .addWater, at: now))
        let fromRestoredPhone = WatchGlance(kcal: 0, kcalGoal: 2000, water: 0, waterGoal: 8, updatedAt: now + 7200)
        queue.settle(with: fromRestoredPhone, now: now + 7200)
        #expect(queue.pending().count == 1)                       // still offered to the new phone
        queue.settle(with: fromRestoredPhone, now: now + WatchActionQueue.maxAge)
        #expect(queue.pending().isEmpty)
    }
}

@Suite("Watch actions: the less common taps")
struct WatchActionEdgeTests {
    @Test("stop fast from the Watch joins the queue as a stop")
    func stopFast() {
        let d = TestDefaults.make()
        var s = full()
        s.fasting = WidgetFasting(active: .init(startedAt: now - 3600, targetMinutes: 960), nextTargetMinutes: 960)
        WidgetSnapshotStore.save(s, defaults: d)
        #expect(WatchActionReceiver.enqueue(WatchAction(kind: .stopFast, at: now), defaults: d, enabled: true))
        #expect(WidgetActionQueue(defaults: d).pending().map(\.kind) == [.stopFast])
        #expect(WidgetSnapshotStore.loadResolved(at: now + 60, defaults: d)?.fasting?.active == nil)
    }

    @Test("a meal no longer among the iPhone's favourites still logs, counted with the Watch's calories")
    func mealNotInFavourites() {
        let d = TestDefaults.make()
        WidgetSnapshotStore.save(full(), defaults: d)              // no favourites on the iPhone now
        let tap = WatchAction(kind: .logMeal(templateId: "old", kcal: 250), at: now + 60)
        #expect(WatchActionReceiver.enqueue(tap, defaults: d, enabled: true))
        #expect(WidgetActionQueue(defaults: d).pending().first?.kind
            == .logMeal(templateId: "old", kcal: 250, protein: 0, carbs: 0, fat: 0))
        #expect(WidgetSnapshotStore.loadResolved(at: now + 120, defaults: d)?.todayKcal == 1450)
    }

    @Test("recording nothing leaves the ledger as it was")
    func emptyRecord() {
        let d = TestDefaults.make()
        let ledger = WidgetActionLedger(defaults: d)
        ledger.record(["a"])
        ledger.record([String]())
        #expect(ledger.ids() == ["a"])
    }
}
