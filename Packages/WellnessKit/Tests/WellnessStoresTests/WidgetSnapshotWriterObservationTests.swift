import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessStores
@testable import WellnessServices

// WID-1 / §25: once started, the writer keeps the widgets current by itself — every
// store change it watches schedules a refresh — and without injected closures it saves
// to the App Group, with fasting following the Pro state the app shared there.

private let now = at(2026, 9, 30, 12)

@MainActor
private final class Saved {
    var snapshots: [WidgetSnapshot] = []
    var reloads = 0
}

@Suite("WidgetSnapshotWriter: watching the stores")
@MainActor
struct WidgetSnapshotWriterObservationTests {
    private func writer(_ h: StoreHarness, _ saved: Saved, prefs: Preferences? = nil) async throws -> WidgetSnapshotWriter {
        try await h.data.saveProfile(Fixture.profile(calorieTarget: 2000))
        await h.profile.load()
        return WidgetSnapshotWriter(
            profile: h.profile, meals: h.meals, workouts: h.workouts, sleep: h.sleep, calendar: h.calendar,
            preferences: prefs ?? Preferences(defaults: TestDefaults.make()),
            water: h.water, laterFeatures: LaterFeatures(waterTracking: true, labelScan: false),
            fasting: h.fasting, fastingUnlocked: { true },
            now: h.clock.read, debounce: .milliseconds(10),
            save: { saved.snapshots.append($0) }, reload: { _ in saved.reloads += 1 })
    }

    private func meal(_ h: StoreHarness, id: String, kcal: Double) -> Meal {
        Fixture.meal(id: id, date: LocalDate(h.clock.now).intValue, name: "Lunch",
                     items: [Fixture.mealItem(id: "\(id)-i", mealId: id, kcal: kcal)])
    }

    @Test("a meal logged after start reaches the widgets without anyone calling refresh")
    func mealChange() async throws {
        let h = try StoreHarness(now: now)
        let saved = Saved()
        let w = try await writer(h, saved)
        w.start()
        try await h.meals.addMeal(meal(h, id: "m1", kcal: 500))
        #expect(await eventually { saved.snapshots.last?.todayKcal == 500 })
        #expect(saved.reloads >= 1)
    }

    @Test("it keeps watching: a second change after the first refresh is written too")
    func keepsWatching() async throws {
        let h = try StoreHarness(now: now)
        let saved = Saved()
        let w = try await writer(h, saved)
        w.start()
        try await h.meals.addMeal(meal(h, id: "m1", kcal: 500))
        #expect(await eventually { saved.snapshots.last?.todayKcal == 500 })
        try await h.meals.addMeal(meal(h, id: "m2", kcal: 300))
        #expect(await eventually { saved.snapshots.last?.todayKcal == 800 })
    }

    @Test("start twice watches once: one change, one refresh")
    func startIsIdempotent() async throws {
        let h = try StoreHarness(now: now)
        let saved = Saved()
        let w = try await writer(h, saved)
        w.start(); w.start()
        try await h.meals.addMeal(meal(h, id: "m1", kcal: 500))
        #expect(await eventually { !saved.snapshots.isEmpty })
        #expect(await eventually(timeout: .milliseconds(150)) { saved.snapshots.count > 1 } == false)
    }

    @Test("favouriting a template updates the favourite-meals widget")
    func favoriteChange() async throws {
        let h = try StoreHarness(now: now)
        try await h.data.insertFood(Fixture.food(id: "oats", kcal: 380))
        try await h.meals.insertMealTemplate(Fixture.mealTemplate(
            id: "t", name: "Oats", items: [Fixture.mealTemplateItem(templateId: "t", foodId: "oats")]))
        await h.meals.loadFoods()
        let saved = Saved()
        let w = try await writer(h, saved)
        w.start()
        try await h.meals.toggleFavorite(id: "t")
        #expect(await eventually { saved.snapshots.last?.favoriteMeals?.map(\.id) == ["t"] })
    }

    @Test("a glass of water and a fast started after start are written")
    func waterAndFast() async throws {
        let h = try StoreHarness(now: now)
        let saved = Saved()
        let prefs = Preferences(defaults: TestDefaults.make())
        prefs.waterTrackingEnabled = true
        let w = try await writer(h, saved, prefs: prefs)
        await h.water.load()
        w.start()
        #expect(await h.water.addGlass())
        #expect(await eventually { saved.snapshots.last?.waterGlasses == 1 })
        #expect(await h.fasting.start(preset: .sixteenEight))
        #expect(await eventually { saved.snapshots.last?.fasting?.active != nil })
    }
}

@Suite("WidgetSnapshotWriter: the App Group path")
@MainActor
struct WidgetSnapshotWriterAppGroupTests {
    @Test("without a save closure the snapshot lands in the App Group the widgets read")
    func savesToAppGroup() async throws {
        let h = try StoreHarness(now: now)
        try await h.data.saveProfile(Fixture.profile(calorieTarget: 2000))
        await h.profile.load()
        let d = TestDefaults.make()
        var reloads = 0
        let w = WidgetSnapshotWriter(
            profile: h.profile, meals: h.meals, workouts: h.workouts, sleep: h.sleep, calendar: h.calendar,
            preferences: Preferences(defaults: TestDefaults.make()), fasting: h.fasting,
            now: h.clock.read, reload: { _ in reloads += 1 }, defaults: d)
        await w.refresh()
        let stored = try #require(WidgetSnapshotStore.load(defaults: d))
        #expect(stored.kcalGoal == 2000 && stored.updatedAt == now && reloads == 1)
        // Fasting follows the Pro state shared in that App Group: with the subscription
        // off, the build's flag decides.
        #expect((stored.fasting != nil) == (ReleaseScope.proSubscription ? false : ReleaseScope.proFasting))
    }
}
