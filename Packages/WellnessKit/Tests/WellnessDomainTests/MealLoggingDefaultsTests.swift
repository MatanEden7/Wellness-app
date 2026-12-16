import Foundation
import Testing
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

@Suite("Logging speed — the defaults")
struct MealLoggingDefaultsTests {
    @Test("a new meal's slot follows the time of day, edges included")
    func slotByTime() {
        #expect(MealLoggingDefaults.slot(at: at(2026, 3, 10, 7)) == .breakfast)
        #expect(MealLoggingDefaults.slot(at: at(2026, 3, 10, 10, 59)) == .breakfast)
        #expect(MealLoggingDefaults.slot(at: at(2026, 3, 10, 11)) == .lunch)
        #expect(MealLoggingDefaults.slot(at: at(2026, 3, 10, 15, 30)) == .snack)
        #expect(MealLoggingDefaults.slot(at: at(2026, 3, 10, 19)) == .dinner)
        #expect(MealLoggingDefaults.slot(at: at(2026, 3, 10, 23)) == .late)
        #expect(MealLoggingDefaults.slot(at: at(2026, 3, 10, 2)) == .late)
    }

    @Test("the slot is read in the calendar's own time zone")
    func slotTimeZone() {
        var jerusalem = Calendar.wellnessGregorian
        jerusalem.timeZone = TestZones.jerusalem
        let morningInJerusalem = at(2026, 3, 10, 8, zone: TestZones.jerusalem)
        #expect(MealLoggingDefaults.slot(at: morningInJerusalem, calendar: jerusalem) == .breakfast)
    }

    @Test("only a new, empty meal opens the picker, and only once")
    func picker() {
        #expect(MealLoggingDefaults.opensFoodPicker(isNew: true, itemCount: 0, alreadyOpened: false))
        #expect(!MealLoggingDefaults.opensFoodPicker(isNew: true, itemCount: 0, alreadyOpened: true))
        #expect(!MealLoggingDefaults.opensFoodPicker(isNew: true, itemCount: 2, alreadyOpened: false))
        #expect(!MealLoggingDefaults.opensFoodPicker(isNew: false, itemCount: 0, alreadyOpened: false))
    }

    @Test("a picked food starts at the portion logged last time, in display units")
    func lastPortion() {
        let rice = Fixture.food(id: "rice", name: "אורז", unit: "100g")
        let egg = Fixture.food(id: "egg", name: "ביצה", unit: "piece")
        let milk = Fixture.food(id: "milk", name: "חלב", unit: "ml")
        let usage = FoodUsage(scores: [:], lastAmounts: ["rice": 1.5, "egg": 2, "milk": 200])
        #expect(MealLoggingDefaults.startingAmount(for: rice, usage: usage) == 150)   // stored per 100 g
        #expect(MealLoggingDefaults.startingAmount(for: egg, usage: usage) == 2)
        #expect(MealLoggingDefaults.startingAmount(for: milk, usage: usage) == 200)
    }

    @Test("never logged, or a bad last amount: the food's usual amount")
    func fallback() {
        let rice = Fixture.food(id: "rice", name: "אורז", unit: "100g")
        let milk = Fixture.food(id: "milk", name: "חלב", unit: "ml")
        #expect(MealLoggingDefaults.startingAmount(for: rice, usage: .none) == 100)
        #expect(MealLoggingDefaults.startingAmount(for: milk, usage: .none) == 250)
        #expect(MealLoggingDefaults.startingAmount(for: rice, usage: .none, fallback: 40) == 40)
        let bad = FoodUsage(scores: [:], lastAmounts: ["rice": 0])
        #expect(MealLoggingDefaults.startingAmount(for: rice, usage: bad) == 100)
    }
}
