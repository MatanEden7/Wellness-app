import Testing
import Foundation
import WellnessModels
import WellnessServices
import WellnessTestSupport
@testable import WellnessStores

@MainActor
@Suite("Water store")
struct WaterFeatureStoreTests {
    @Test("defaults: no glasses, goal 8, glass 250 ml")
    func defaults() async throws {
        let h = try StoreHarness()
        await h.water.load()
        #expect(h.water.glasses == 0)
        #expect(h.water.goal == WaterDay.defaultGoalGlasses)
        #expect(h.water.glassMl == WaterDay.defaultGlassMl)
        #expect(!h.water.canRemove)
        #expect(h.water.progress == 0)
    }

    @Test("+1 and −1 change today's count and never go below zero")
    func addAndRemove() async throws {
        let h = try StoreHarness()
        await h.water.addGlass()
        await h.water.addGlass()
        #expect(h.water.glasses == 2)
        #expect(await h.water.removeGlass())
        #expect(await h.water.removeGlass())
        #expect(!(await h.water.removeGlass()))
        #expect(h.water.glasses == 0)
        #expect(try await h.data.allWaterDays().count == 1)
    }

    @Test("the glass size and goal come from Settings; progress caps at the goal")
    func settings() async throws {
        let h = try StoreHarness()
        h.waterPrefs.waterGlassMl = 330
        h.waterPrefs.waterGoalGlasses = 2
        for _ in 0..<3 { await h.water.addGlass() }
        #expect(h.water.today?.totalMl == 990)
        #expect(h.water.progress == 1)
        #expect(h.water.reachedGoal)
    }

    @Test("settings are clamped to their ranges")
    func clamped() {
        let prefs = Preferences(suiteName: "water-\(UUID().uuidString)")
        prefs.waterGlassMl = 5
        prefs.waterGoalGlasses = 99
        #expect(prefs.waterGlassMl == WaterDay.glassMlRange.lowerBound)
        #expect(prefs.waterGoalGlasses == WaterDay.goalGlassesRange.upperBound)
    }

    @Test("a new day starts at zero; the week keeps the old one")
    func newDay() async throws {
        let h = try StoreHarness()
        await h.water.addGlass()
        h.clock.advance(by: 24 * 3600)
        await h.water.load()
        #expect(h.water.glasses == 0)
        #expect(h.water.week.map(\.glasses) == [1])
        await h.water.addGlass()
        #expect(h.water.week.map(\.glasses) == [1, 1])
    }

    @Test("the day cap stops a runaway +1")
    func cap() async throws {
        let h = try StoreHarness()
        for _ in 0..<WaterDay.maxGlasses { await h.water.addGlass() }
        #expect(!h.water.canAdd)
        #expect(!(await h.water.addGlass()))
        #expect(h.water.glasses == WaterDay.maxGlasses)
    }

    @Test("Health gets each glass only when connected, and a −1 takes the newest back")
    func healthWrites() async throws {
        let h = try StoreHarness()
        await h.water.addGlass()
        #expect(h.healthSource.savedWater.isEmpty)   // not connected

        await h.health.connect()
        await h.water.addGlass()
        await h.water.addGlass()
        #expect(h.healthSource.savedWater.map(\.ml) == [250, 250])
        await h.water.removeGlass()
        #expect(h.healthSource.savedWater.count == 1)

        h.waterPrefs.waterWritesToHealth = false
        await h.water.addGlass()
        #expect(h.healthSource.savedWater.count == 1)
    }

    @Test("every change tells the widget")
    func onChange() async throws {
        let h = try StoreHarness()
        var changes = 0
        h.water.onChange = { changes += 1 }
        await h.water.addGlass()
        await h.water.removeGlass()
        #expect(changes == 2)
    }

    @Test("the shipped flag keeps water hidden; a user switch is needed even when on")
    func flags() {
        #expect(LaterFeatures.current.waterTracking == ReleaseScope.showsWaterTracking)
        #expect(!LaterFeatures.allOn.showsWater(enabledByUser: false))
        #expect(LaterFeatures.allOn.showsWater(enabledByUser: true))
        #expect(!LaterFeatures(waterTracking: false, labelScan: false).showsWater(enabledByUser: true))
    }
}
