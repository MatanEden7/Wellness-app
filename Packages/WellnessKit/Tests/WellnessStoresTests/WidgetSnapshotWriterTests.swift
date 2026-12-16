import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessStores
@testable import WellnessServices

// WID-1: the snapshot writer's wiring against real in-memory SwiftData and a fixed clock.
// Nothing here touches the app group or WidgetKit: save and reload are recorded closures.

private let now = at(2026, 9, 30)    // a Wednesday

@MainActor
private final class Recorder {
    var saved: [WidgetSnapshot] = []
    var reloads = 0
    var kinds: [Set<String>] = []
}

@Suite("WidgetSnapshotWriter")
@MainActor
struct WidgetSnapshotWriterTests {
    /// Builds a writer over `h`'s stores; `profile` is saved first, then loaded.
    private func makeWriter(
        _ h: StoreHarness, profile: UserProfile?, recorder: Recorder, debounce: Duration = .milliseconds(20)
    ) async throws -> WidgetSnapshotWriter {
        if let profile { try await h.data.saveProfile(profile) }
        await h.profile.load()
        return WidgetSnapshotWriter(
            profile: h.profile, meals: h.meals, workouts: h.workouts, sleep: h.sleep, calendar: h.calendar,
            preferences: Preferences(defaults: TestDefaults.make()),
            now: h.clock.read, debounce: debounce,
            save: { recorder.saved.append($0) }, reload: { recorder.reloads += 1; recorder.kinds.append($0) })
    }

    private var profile: UserProfile {
        Fixture.profile(calorieTarget: 2400, proteinTargetG: 160, fatTargetG: 70, carbsTargetG: 280)
    }

    @Test func refreshSavesTodaysTotalsAgainstTheProfileTargetsAndReloadsWidgets() async throws {
        let h = try StoreHarness(now: now)
        try await h.data.insertMeal(Fixture.meal(id: "m", date: 20260930, name: "Lunch", items: [
            Fixture.mealItem(id: "i", mealId: "m", kcal: 650, protein: 45, carbs: 60, fat: 20)]))
        let rec = Recorder()
        let writer = try await makeWriter(h, profile: profile, recorder: rec)
        await writer.refresh()
        let snap = try #require(rec.saved.last)
        #expect(snap.todayKcal == 650 && snap.todayProtein == 45)
        #expect(snap.kcalGoal == 2400 && snap.proteinGoal == 160)
        #expect(snap.weekAdherence.count == 7 && snap.weekAdherence[3].mealsLogged)   // Wednesday
        #expect(rec.reloads == 1)
    }

    @Test("weight, fasting and the sleep goal reach the snapshot; fasting only when unlocked and shown")
    func homeScreenFields() async throws {
        let h = try StoreHarness(now: now)
        try await h.data.saveProfile(profile)
        await h.profile.load()
        #expect(await h.bodyWeight.add(kg: 74.5, at: now.addingTimeInterval(-3600)))
        #expect(await h.fasting.start(preset: .sixteenEight))
        let rec = Recorder()
        func writer(unlocked: Bool) -> WidgetSnapshotWriter {
            WidgetSnapshotWriter(
                profile: h.profile, meals: h.meals, workouts: h.workouts, sleep: h.sleep, calendar: h.calendar,
                preferences: h.fastingPrefs, bodyWeight: h.bodyWeight, fasting: h.fasting,
                fastingUnlocked: { unlocked },
                now: h.clock.read, save: { rec.saved.append($0) }, reload: { _ in })
        }

        await writer(unlocked: true).refresh()
        let snap = try #require(rec.saved.last)
        #expect(snap.weightKg == 74.5)
        #expect(snap.weightTrend?.count == 1)
        #expect(snap.sleepGoalHours == h.fastingPrefs.sleepGoalHours)
        #expect(snap.fasting?.active?.startedAt == h.fasting.active?.startedAt)
        #expect(snap.fasting?.nextTargetMinutes == 16 * 60)

        await writer(unlocked: false).refresh()
        #expect(rec.saved.last?.fasting == nil)

        h.fastingPrefs.fastingShown = false
        await writer(unlocked: true).refresh()
        #expect(rec.saved.last?.fasting == nil)
    }

    @Test func waterShowsOnlyWithTheFlagAndTheUserSwitch() async throws {
        let h = try StoreHarness(now: now)
        try await h.data.saveProfile(profile)
        await h.profile.load()
        await h.water.addGlass()
        await h.water.addGlass()
        let rec = Recorder()
        func writer(_ features: LaterFeatures) -> WidgetSnapshotWriter {
            WidgetSnapshotWriter(
                profile: h.profile, meals: h.meals, workouts: h.workouts, sleep: h.sleep, calendar: h.calendar,
                preferences: h.waterPrefs, water: h.water, laterFeatures: features,
                now: h.clock.read, save: { rec.saved.append($0) }, reload: { _ in })
        }

        await writer(.allOn).refresh()
        #expect(rec.saved.last?.showsWater == false)      // user switch off

        h.waterPrefs.waterTrackingEnabled = true
        await writer(LaterFeatures(waterTracking: false, labelScan: false)).refresh()
        #expect(rec.saved.last?.waterGlasses == nil)       // flag off

        await writer(.allOn).refresh()
        let snap = try #require(rec.saved.last)
        #expect(snap.waterGlasses == 2 && snap.waterGoal == 8)
        #expect(snap.waterProgress == 0.25)
        // After midnight the count reads zero until the app writes again.
        #expect(snap.resolved(at: now.addingTimeInterval(86_400)).waterGlasses == 0)
    }

    @Test func noProfileWritesNothing() async throws {
        let h = try StoreHarness(now: now)
        let rec = Recorder()
        let writer = try await makeWriter(h, profile: nil, recorder: rec)
        await writer.refresh()
        #expect(rec.saved.isEmpty && rec.reloads == 0)
    }

    @Test func aBurstOfScheduledRefreshesCoalescesIntoOne() async throws {
        let h = try StoreHarness(now: now)
        let rec = Recorder()
        let writer = try await makeWriter(h, profile: profile, recorder: rec, debounce: .milliseconds(40))
        for _ in 0..<5 { writer.scheduleRefresh() }

        #expect(await eventually { rec.saved.count >= 1 })
        // Give any stray second refresh the chance to land before counting.
        #expect(await eventually(timeout: .milliseconds(150)) { rec.saved.count > 1 } == false)
        #expect(rec.saved.count == 1)
        #expect(rec.reloads == 1)
    }

    // MARK: Reload budget — reloads counted per action

    @Test("first write reloads every widget; an unchanged write reloads none")
    func unchangedWriteReloadsNothing() async throws {
        let h = try StoreHarness(now: now)
        let rec = Recorder()
        let writer = try await makeWriter(h, profile: profile, recorder: rec)
        await writer.refresh()
        #expect(rec.kinds == [WidgetGallery.allKinds])
        await writer.refresh()
        await writer.refresh()
        #expect(rec.reloads == 1 && rec.saved.count == 3)
    }

    @Test("logging a meal reloads the calorie widgets only")
    func mealReloadsCalorieKinds() async throws {
        let h = try StoreHarness(now: now)
        let rec = Recorder()
        let writer = try await makeWriter(h, profile: profile, recorder: rec)
        await writer.refresh()
        try await h.data.insertMeal(Fixture.meal(id: "m", date: 20260930, name: "Lunch", items: [
            Fixture.mealItem(id: "i", mealId: "m", kcal: 500, protein: 30, carbs: 40, fat: 10)]))
        await writer.refresh()
        #expect(rec.reloads == 2)
        let kinds = try #require(rec.kinds.last)
        #expect(kinds.isSuperset(of: ["Home.calories", "Home.protein", "Home.nutrition", "TodayWidget", "LockScreenCalorie"]))
        #expect(kinds.isDisjoint(with: ["Home.stat.sleep", "Home.stat.weight", "Home.lastNightSleep", "NextUpWidget"]))
        #expect(kinds.count < WidgetGallery.allKinds.count / 2)
    }

    @Test("three foods logged in a burst: one reload")
    func burstOfFoodsReloadsOnce() async throws {
        let h = try StoreHarness(now: now)
        let rec = Recorder()
        let writer = try await makeWriter(h, profile: profile, recorder: rec, debounce: .milliseconds(40))
        await writer.refresh()
        for n in 0..<3 {
            try await h.data.insertMeal(Fixture.meal(id: "m\(n)", date: 20260930, name: "Snack", items: [
                Fixture.mealItem(id: "i\(n)", mealId: "m\(n)", kcal: 100, protein: 5, carbs: 10, fat: 3)]))
            writer.scheduleRefresh()
        }
        #expect(await eventually { rec.saved.count >= 2 })
        #expect(await eventually(timeout: .milliseconds(150)) { rec.saved.count > 2 } == false)
        #expect(rec.reloads == 2)
        #expect(rec.saved.last?.todayKcal == 300)
    }

    @Test("a relaunch compares with the snapshot already in the App Group")
    func relaunchReadsThePreviousSnapshot() async throws {
        let h = try StoreHarness(now: now)
        try await h.data.saveProfile(profile)
        await h.profile.load()
        let defaults = TestDefaults.make()
        var reloads: [Set<String>] = []
        func launch() -> WidgetSnapshotWriter {
            WidgetSnapshotWriter(
                profile: h.profile, meals: h.meals, workouts: h.workouts, sleep: h.sleep, calendar: h.calendar,
                preferences: Preferences(defaults: TestDefaults.make()), now: h.clock.read,
                reload: { reloads.append($0) }, defaults: defaults)
        }
        await launch().refresh()
        await launch().refresh()
        #expect(reloads == [WidgetGallery.allKinds])
    }
}
