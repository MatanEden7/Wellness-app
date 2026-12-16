import Testing
import Foundation
@testable import WellnessUI
@testable import WellnessModels

private let cal = Calendar.wellnessGregorian

@Suite("Weight entry (SET-7)")
struct WeightEntryTests {
    @Test func acceptsValuesInRangeInEitherUnit() {
        #expect(WeightEntry.kg(from: "75", unit: .kg) == 75)
        #expect(WeightEntry.kg(from: "75,5", unit: .kg) == 75.5)
        let fromLb = WeightEntry.kg(from: "165", unit: .lb)!
        #expect(abs(fromLb - 74.8) < 0.1)
    }

    @Test func rejectsZeroHugeAndGarbage() {
        for text in ["0", "900", "29", "301", "", "abc", "1e309", "nan"] {
            #expect(WeightEntry.kg(from: text, unit: .kg) == nil, "\(text) should be rejected")
        }
        #expect(WeightEntry.kg(from: "700", unit: .lb) == nil)   // > 300 kg
    }

    @Test func formatsBackInTheChosenUnit() {
        #expect(WeightEntry.text(forKg: 75, unit: .kg) == "75.0")
        #expect(WeightEntry.text(forKg: 75, unit: .lb) == "165.3")
    }
}

@Suite("Goal eligibility (PROD-1, PROD-2)")
struct GoalEligibilityTests {
    @Test func minorsAreNotOfferedFatLoss() {
        #expect(GoalEligibility.fatLossRestriction(ageYears: 17, weightKg: 70, heightCm: 175) == .underEighteen)
        #expect(GoalEligibility.fatLossRestriction(ageYears: 18, weightKg: 70, heightCm: 175) == nil)
    }

    @Test func underweightIsNotOfferedFatLoss() {
        // 50 kg at 180 cm: BMI 15.4
        #expect(GoalEligibility.fatLossRestriction(ageYears: 30, weightKg: 50, heightCm: 180) == .underweight)
        // 58 kg at 180 cm: BMI 17.9, under 18.5 but above the 17 a loosened threshold would use
        #expect(GoalEligibility.fatLossRestriction(ageYears: 30, weightKg: 58, heightCm: 180) == .underweight)
        // 60 kg at 180 cm: BMI 18.5 (boundary is inclusive of "not under")
        #expect(GoalEligibility.fatLossRestriction(ageYears: 30, weightKg: 60.0, heightCm: 180) == nil)
    }
}

@Suite("Goal overrides (GAP-2)")
struct GoalOverrideTests {
    @Test func enforcesRanges() {
        #expect(GoalOverride.parse("2500", in: 800...20_000) == 2500)
        #expect(GoalOverride.parse("799", in: 800...20_000) == nil)
        #expect(GoalOverride.parse("20001", in: 800...20_000) == nil)
        #expect(GoalOverride.parse("9", in: 10...600) == nil)
        #expect(GoalOverride.parse("600", in: 10...600) == 600)
        #expect(GoalOverride.isBlankOrValid("  ", in: 10...600))
        #expect(!GoalOverride.isBlankOrValid("x", in: 10...600))
    }
}

@Suite("Event sheet defaults (CAL-5)")
struct EventDefaultsTests {
    @Test("a tapped day (midnight) defaults to the next round half hour, not 00:00") @MainActor
    func defaultStartIsNotMidnight() {
        let tapped = cal.date(from: DateComponents(year: 2026, month: 3, day: 9))!
        let now = cal.date(from: DateComponents(year: 2026, month: 3, day: 1, hour: 14, minute: 20))!
        let start = EventDraftRules.defaultStart(on: tapped, now: now)
        let c = cal.dateComponents([.year, .month, .day, .hour, .minute], from: start)
        #expect(c.day == 9 && c.month == 3)
        #expect(c.hour == 14 && c.minute == 30)
    }

    @Test @MainActor func lateEveningDoesNotRollIntoTomorrow() {
        let day = cal.date(from: DateComponents(year: 2026, month: 3, day: 9))!
        let now = cal.date(from: DateComponents(year: 2026, month: 3, day: 1, hour: 23, minute: 40))!
        let c = cal.dateComponents([.day, .hour, .minute], from: EventDraftRules.defaultStart(on: day, now: now))
        #expect(c.day == 9 && c.hour == 23 && c.minute == 30)
    }
}

@Suite("Router")
struct RouterTests {
    @Test @MainActor func navigateSelectsTabAndPushesOntoItsPath() {
        let r = AppRouter()
        r.navigate(to: .workoutSession(id: "s1"), in: .workouts)
        #expect(r.selectedTab == .workouts)
        #expect(r.workoutsPath == [.workoutSession(id: "s1")])
        #expect(r.dashboardPath.isEmpty)
        r.popToRoot(tab: .workouts)
        #expect(r.workoutsPath.isEmpty)
    }

    @Test @MainActor func selectSwitchesTabWithoutTouchingPaths() {
        let r = AppRouter()
        r.select(.sleep)
        #expect(r.selectedTab == .sleep)
        #expect(r.sleepPath.isEmpty)
    }
}
