import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessStores
@testable import WellnessServices

// Widget and Watch freshness end to end (§25): every way data is written — in the app,
// from a widget / control / Live Activity button, from the Watch, from a Siri intent's own
// store, from Apple Health in the background — ends in one snapshot save that carries the
// new numbers, one WidgetKit reload of exactly the kinds that show them, and the Watch
// glance built from that save (the app's `save` pushes it: `WatchGlanceSender.send`).

private let now = at(2026, 9, 30, 12)

@MainActor
private final class Recorder {
    var saves: [WidgetSnapshot] = []
    var reloads: [Set<String>] = []
}

@MainActor
private struct Rig {
    let h: StoreHarness
    let rec = Recorder()
    let group = TestDefaults.make()          // the App Group: snapshot and tap queue
    let writer: WidgetSnapshotWriter
    let inbox: WidgetActionInbox
    let outside: OutsideWriteRefresh

    init() async throws {
        h = try StoreHarness(now: now)
        try await h.data.saveProfile(Fixture.profile(calorieTarget: 2000))
        await h.profile.load()
        let prefs = Preferences(defaults: TestDefaults.make())
        prefs.waterTrackingEnabled = true
        let rec = rec, group = group
        writer = WidgetSnapshotWriter(
            profile: h.profile, meals: h.meals, workouts: h.workouts, sleep: h.sleep, calendar: h.calendar,
            preferences: prefs, water: h.water, laterFeatures: LaterFeatures(waterTracking: true, labelScan: false),
            health: h.health, bodyWeight: h.bodyWeight, fasting: h.fasting, fastingUnlocked: { true },
            now: h.clock.read, debounce: .milliseconds(10),
            // As the app: into the App Group (where taps and the Watch read it), and the
            // Watch glance goes from the same save.
            save: { rec.saves.append($0); WidgetSnapshotStore.save($0, defaults: group) },
            reload: { rec.reloads.append($0) })
        inbox = WidgetActionInbox(queue: WidgetActionQueue(defaults: group), water: h.water, calendar: h.calendar,
                                  fasting: h.fasting, meals: h.meals)
        outside = OutsideWriteRefresh(inbox: inbox, writer: writer, bodyWeight: h.bodyWeight, health: h.health)
        await h.water.load()
        await h.bodyWeight.load()
        await writer.refresh()                   // the launch snapshot
        writer.start()
    }

    /// Runs one write and waits until things are quiet. Returns the reloads it caused.
    func after(_ write: () async throws -> Void) async throws -> (reloads: [Set<String>], last: WidgetSnapshot?) {
        let saves = rec.saves.count, reloads = rec.reloads.count
        try await write()
        _ = await eventually { rec.saves.count > saves }
        // Quiet: the debounced refresh the store change also scheduled has run.
        _ = await eventually(timeout: .milliseconds(120)) { false }
        return (Array(rec.reloads[reloads...]), rec.saves.last)
    }

    /// The kinds that show `part`.
    static func kinds(_ part: WidgetReloadPlan.Part) -> Set<String> {
        Set(WidgetReloadPlan.parts.filter { $0.value.contains(part) }.keys)
    }

    func glance(_ s: WidgetSnapshot?) -> WatchGlance? { s.map { WatchGlance(snapshot: $0, now: h.clock.now) } }
}

@Suite("Data freshness: every write reaches the widgets and the Watch in one go", .serialized)
@MainActor
struct DataFreshnessTests {
    /// One reload (a second save after it changes nothing, so reloads nothing), and it
    /// covers every kind that shows `part`.
    private func expectOneReload(_ r: [Set<String>], of part: WidgetReloadPlan.Part,
                                 sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(r.count == 1, "reloads: \(r)", sourceLocation: sourceLocation)
        #expect(Rig.kinds(part).isSubset(of: r.first ?? []), sourceLocation: sourceLocation)
    }

    private func meal(_ h: StoreHarness, id: String, kcal: Double) -> Meal {
        Fixture.meal(id: id, date: LocalDate(h.clock.now).intValue, name: "Lunch",
                     items: [Fixture.mealItem(id: "\(id)-i", mealId: id, kcal: kcal)])
    }

    // MARK: Written in the app

    @Test("a meal logged, then deleted")
    func meal() async throws {
        let rig = try await Rig()
        let added = try await rig.after { try await rig.h.meals.addMeal(meal(rig.h, id: "m1", kcal: 640)) }
        expectOneReload(added.reloads, of: .nutrition)
        #expect(added.last?.todayKcal == 640 && rig.glance(added.last)?.kcal == 640)
        let deleted = try await rig.after { try await rig.h.meals.deleteMeal(id: "m1") }
        expectOneReload(deleted.reloads, of: .nutrition)
        #expect(deleted.last?.todayKcal == 0 && rig.glance(deleted.last)?.kcal == 0)
    }

    @Test("a glass of water")
    func water() async throws {
        let rig = try await Rig()
        let r = try await rig.after { _ = await rig.h.water.addGlass() }
        expectOneReload(r.reloads, of: .water)
        #expect(r.last?.waterGlasses == 1 && rig.glance(r.last)?.water == 1)
    }

    @Test("a workout finished")
    func workout() async throws {
        let rig = try await Rig()
        let session = try await rig.h.workouts.startSession(templateId: nil)
        let r = try await rig.after { try await rig.h.workouts.endSession(session.id) }
        expectOneReload(r.reloads, of: .streak)
        #expect(r.last?.lastWorkoutDate != nil)
    }

    @Test("a fast started, then stopped")
    func fast() async throws {
        let rig = try await Rig()
        let started = try await rig.after { _ = await rig.h.fasting.start(preset: .sixteenEight) }
        expectOneReload(started.reloads, of: .fasting)
        #expect(rig.glance(started.last)?.fastStartedAt != nil)
        let stopped = try await rig.after { _ = await rig.h.fasting.stop() }
        expectOneReload(stopped.reloads, of: .fasting)
        #expect(rig.glance(stopped.last)?.fastStartedAt == nil)
    }

    @Test("a weigh-in")
    func weight() async throws {
        let rig = try await Rig()
        let r = try await rig.after { _ = await rig.h.bodyWeight.add(kg: 81.4) }
        expectOneReload(r.reloads, of: .weight)
        #expect(r.last?.weightKg == 81.4)
    }

    @Test("a calendar event added, then marked done")
    func calendar() async throws {
        let rig = try await Rig()
        let event = Fixture.event(id: "run", title: "Run", type: .workout, scheduledAt: now.addingTimeInterval(3600))
        let added = try await rig.after { try await rig.h.calendar.addEvent(event) }
        expectOneReload(added.reloads, of: .schedule)
        #expect(rig.glance(added.last)?.nextWorkoutTitle == "Run")
        let done = try await rig.after { try await rig.h.calendar.completeEvent("run", on: now) }
        expectOneReload(done.reloads, of: .schedule)
        #expect(done.last?.todayEventsDone == 1)
    }

    @Test("a night's sleep")
    func sleep() async throws {
        let rig = try await Rig()
        let night = Fixture.sleep(id: "n", startedAt: at(2026, 9, 29, 23), endedAt: at(2026, 9, 30, 7))
        let r = try await rig.after { try await rig.h.sleep.insertSleep(night) }
        expectOneReload(r.reloads, of: .sleep)
        #expect(r.last?.lastNightMinutes == 480)
    }

    // MARK: Written outside the app's stores

    @Test("a widget button tap: queued in the extension, written and shown on the signal")
    func widgetTap() async throws {
        let rig = try await Rig()
        #expect(WidgetIntentHandler.addWater(defaults: rig.group, at: now, enabled: true))
        let r = try await rig.after { await rig.outside.refresh(after: .taps) }
        expectOneReload(r.reloads, of: .water)
        #expect(rig.h.water.glasses == 1 && rig.glance(r.last)?.water == 1)
        #expect(WidgetActionQueue(defaults: rig.group).pending().isEmpty)
    }

    @Test("a Live Activity / control tap: the fast starts and the Watch hears of it")
    func fastTap() async throws {
        let rig = try await Rig()
        #expect(WidgetIntentHandler.toggleFast(defaults: rig.group, at: now, enabled: true,
                                               subscriptionEnabled: false, flagOn: { _ in true }))
        let r = try await rig.after { await rig.outside.refresh(after: .taps) }
        expectOneReload(r.reloads, of: .fasting)
        #expect(rig.h.fasting.active != nil && rig.glance(r.last)?.fastStartedAt != nil)
    }

    @Test("a Watch tap: joins the queue, written, and the new glance goes back")
    func watchTap() async throws {
        let rig = try await Rig()
        let tap = WatchAction(kind: .addWater, at: now)
        #expect(WatchActionReceiver.enqueue(tap, defaults: rig.group, enabled: true))
        let r = try await rig.after { await rig.outside.refresh(after: .taps) }
        expectOneReload(r.reloads, of: .water)
        #expect(rig.glance(r.last)?.water == 1)
    }

    @Test("a Siri weigh-in saved by the intent's own store: unseen until the signal, then shown")
    func intentWeight() async throws {
        let rig = try await Rig()
        let intentStore = BodyWeightFeatureStore(store: rig.h.data, now: rig.h.clock.read)
        let unseen = try await rig.after { _ = await intentStore.add(kg: 79.9) }
        #expect(unseen.reloads.isEmpty && unseen.last?.weightKg != 79.9)
        let r = try await rig.after { await rig.outside.refresh(after: .bodyWeight) }
        expectOneReload(r.reloads, of: .weight)
        #expect(r.last?.weightKg == 79.9)
    }

    @Test("Apple Health in the background: new steps reach the widgets")
    func healthInBackground() async throws {
        let rig = try await Rig()
        rig.h.healthSource.isAvailable = true
        rig.h.healthSource.summary.steps = 4_000
        _ = try await rig.after { _ = await rig.h.health.connect() }
        rig.h.healthSource.summary.steps = 9_500
        let r = try await rig.after { await rig.outside.refreshAll() }
        expectOneReload(r.reloads, of: .health)
        #expect(r.last?.steps == 9_500)
    }

    @Test("nothing new: a background refresh saves but reloads no widget")
    func quietRefresh() async throws {
        let rig = try await Rig()
        let r = try await rig.after { await rig.outside.refreshAll() }
        #expect(r.reloads.isEmpty)
    }

    // MARK: The app's wiring (App/, not in the package: read as source)

    @Test("the app pushes every save to the Watch and answers every outside write")
    func appWiring() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        func source(_ path: String) throws -> String {
            try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
        }
        let app = try source("App/WellnessApp.swift")
        #expect(app.contains("WatchGlanceSender.shared.send(snapshot)"), "every snapshot save goes to the Watch")
        #expect(app.contains("OutsideWriteSignal.handler = { await outside.refresh(after: $0) }"))
        #expect(app.contains("OutsideWriteSignal.observeDarwin()"))
        #expect(app.contains("WatchGlanceSender.shared.onActions = { await outside.refresh(after: .taps) }"))
        #expect(app.contains("await environment.outsideWrites.refreshAll()"), "coming back to the app")
        #expect(try source("App/BackgroundRefresh.swift").contains("await outside?.refreshAll()"))
        // Every extension / Live Activity tap reloads through here, which signals the app.
        #expect(try source("Packages/WellnessKit/Sources/WellnessServices/WidgetReloader.swift")
            .contains("OutsideWriteSignal.postToApp(.taps)"))
        #expect(try source("Packages/WellnessKit/Sources/WellnessServices/AppIntents/WellnessIntents.swift")
            .contains("await OutsideWriteSignal.post(.bodyWeight)"))
        for file in ["Widgets/WidgetButtons.swift", "Widgets/FavoriteMealsWidget.swift",
                     "Widgets/HomeScreenWidgets.swift", "Widgets/WidgetControls.swift"] {
            let text = try source(file)
            let taps = text.components(separatedBy: "WidgetIntentHandler.").count - 1
            let reloads = text.components(separatedBy: "WidgetReloader.reload(after:").count - 1
            #expect(taps == reloads, "\(file): each tap reloads (and so signals the app)")
        }
    }

    // MARK: The signal

    @Test("the signal reaches the app's handler, in process and from the extension (Darwin)")
    func signal() async throws {
        var heard: [OutsideWrite] = []
        OutsideWriteSignal.handler = { heard.append($0) }
        defer { OutsideWriteSignal.handler = nil }
        #expect(await OutsideWriteSignal.post(.bodyWeight))
        OutsideWriteSignal.observeDarwin()
        OutsideWriteSignal.postToApp(.taps)
        #expect(await eventually { heard == [.bodyWeight, .taps] })
    }

    @Test("no app in this process: the signal is dropped and the write waits for the app")
    func signalWithoutApp() async {
        OutsideWriteSignal.handler = nil
        #expect(await OutsideWriteSignal.post(.taps) == false)
    }
}
