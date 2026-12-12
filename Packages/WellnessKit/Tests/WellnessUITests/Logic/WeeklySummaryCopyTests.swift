import Testing
import Foundation
import WellnessDomain
@testable import WellnessUI

// W1 copy. Runs in the test process language; the catalog keys and their Hebrew
// counterparts are checked by the localization audits.

@Suite("Weekly summary — copy")
struct WeeklySummaryCopyTests {

    @Test("all three numbers, joined, under the neutral title")
    func full() {
        let copy = WeeklySummaryNotifier.copy(for: WeeklySummary(
            workouts: 4, averageKcal: 1850, weightChangeKg: -0.3, loggedDays: 6, metWorkoutGoal: false))
        #expect(copy.title == String(localized: "weeklySummaryTitle", bundle: .module))
        #expect(copy.body.contains("4"))
        #expect(copy.body.contains(1850.formatted(.number.grouping(.automatic))))
        #expect(copy.body.contains("\u{2212}0.3"))
        #expect(!copy.body.contains("%"))
    }

    @Test("the upbeat title comes from training, and only what was measured is said")
    func partial() {
        let copy = WeeklySummaryNotifier.copy(for: WeeklySummary(
            workouts: 3, averageKcal: nil, weightChangeKg: nil, loggedDays: 3, metWorkoutGoal: true))
        #expect(copy.title == String(localized: "weeklySummaryTitleGoalMet", bundle: .module))
        #expect(!copy.body.contains(String(localized: "kcal", bundle: .module)))
    }

    @Test("a weight change that rounds to nothing reads as steady")
    func steady() {
        let copy = WeeklySummaryNotifier.copy(for: WeeklySummary(
            workouts: 0, averageKcal: 2000, weightChangeKg: 0, loggedDays: 5, metWorkoutGoal: false))
        #expect(copy.body.contains(String(localized: "weeklySummaryWeightSteady", bundle: .module)))
    }

    @Test("a gain carries a plus sign, isolated left-to-right for Hebrew text")
    func signed() {
        #expect(WeeklySummaryNotifier.signed(0.4) == "\u{2066}+\(0.4.formatted(.number.precision(.fractionLength(1))))\u{2069}")
    }
}
