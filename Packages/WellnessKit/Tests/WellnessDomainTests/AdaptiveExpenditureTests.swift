import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

@Suite("Adaptive expenditure")
struct AdaptiveExpenditureTests {
    private let cal = Calendar.wellnessGregorian
    private let now = referenceNow   // 10 March 2026, noon

    private func day(_ back: Int, hour: Int = 8) -> Date {
        cal.date(byAdding: .day, value: -back, to: cal.date(bySettingHour: hour, minute: 0, second: 0, of: now)!)!
    }

    private func meals(days: ClosedRange<Int>, kcal: Double) -> [Meal] {
        days.map { back in
            Fixture.meal(id: "m\(back)", date: DateHelpers.dateToInt(day(back)),
                         items: [Fixture.mealItem(id: "i\(back)", mealId: "m\(back)", kcal: kcal)])
        }
    }

    /// One weigh-in every 3 days for 27 days, changing `perWeek` kg a week.
    private func weighIns(start: Double = 80, perWeek: Double) -> [BodyWeightEntry] {
        stride(from: 27, through: 0, by: -3).map { back in
            Fixture.bodyWeight(id: "w\(back)", recordedAt: day(back), kg: start + perWeek * Double(27 - back) / 7)
        }
    }

    @Test("stable weight means expenditure equals intake")
    func stableWeight() throws {
        let est = try #require(AdaptiveExpenditure.estimate(
            meals: meals(days: 1...27, kcal: 2600), weighIns: weighIns(perWeek: 0),
            profile: Fixture.profile(), now: now, calendar: cal))
        #expect(abs(est.tdee - 2600) < 1)
        #expect(abs(est.weeklyWeightChangeKg) < 0.001)
        #expect(est.loggedDays == 27)
        #expect(est.suggestedCalories == est.tdee, "maintenance keeps the target at expenditure")
    }

    @Test("losing half a kilo a week on 2000 kcal means burning about 2550")
    func losingWeight() throws {
        let est = try #require(AdaptiveExpenditure.estimate(
            meals: meals(days: 1...27, kcal: 2000), weighIns: weighIns(perWeek: -0.5),
            profile: Fixture.profile(goal: "fat_loss"), now: now, calendar: cal))
        #expect(abs(est.tdee - 2550) < 1)
        #expect(abs(est.weeklyWeightChangeKg + 0.5) < 0.001)
        #expect(est.suggestedCalories < est.tdee, "fat loss applies a deficit")
    }

    @Test("today and incomplete days are left out of the intake")
    func todayAndIncompleteDaysSkipped() throws {
        var m = meals(days: 1...20, kcal: 2500)
        m += meals(days: 21...25, kcal: 300)            // under 40% of the 2400 formula TDEE
        m += [Fixture.meal(id: "today", date: DateHelpers.dateToInt(now), items: [Fixture.mealItem(kcal: 9000)])]
        let est = try #require(AdaptiveExpenditure.estimate(
            meals: m, weighIns: weighIns(perWeek: 0), profile: Fixture.profile(), now: now, calendar: cal))
        #expect(est.loggedDays == 20)
        #expect(abs(est.averageIntake - 2500) < 0.001)
    }

    @Test("not enough logging or weighing gives no estimate")
    func needsEnoughData() {
        let profile = Fixture.profile()
        #expect(AdaptiveExpenditure.estimate(
            meals: meals(days: 1...10, kcal: 2500), weighIns: weighIns(perWeek: 0),
            profile: profile, now: now, calendar: cal) == nil, "10 logged days")
        #expect(AdaptiveExpenditure.estimate(
            meals: meals(days: 1...27, kcal: 2500), weighIns: Array(weighIns(perWeek: 0).prefix(3)),
            profile: profile, now: now, calendar: cal) == nil, "3 weigh-ins")
        let bunched = (0..<5).map { Fixture.bodyWeight(id: "b\($0)", recordedAt: day($0), kg: 80) }
        #expect(AdaptiveExpenditure.estimate(
            meals: meals(days: 1...27, kcal: 2500), weighIns: bunched,
            profile: profile, now: now, calendar: cal) == nil, "weigh-ins span under 14 days")
    }

    @Test("an implausible result is rejected")
    func implausible() {
        // Gaining 3 kg a week on 1200 kcal: bad input, not a metabolism.
        #expect(AdaptiveExpenditure.estimate(
            meals: meals(days: 1...27, kcal: 1200), weighIns: weighIns(perWeek: 3),
            profile: Fixture.profile(), now: now, calendar: cal) == nil)
    }

    @Test("only a meaningful gap is worth suggesting")
    func suggestionThreshold() {
        func est(_ kcal: Double) -> EnergyEstimate {
            EnergyEstimate(tdee: kcal, averageIntake: kcal, weeklyWeightChangeKg: 0,
                           loggedDays: 20, weighIns: 8, suggestedCalories: kcal)
        }
        #expect(!AdaptiveExpenditure.isWorthSuggesting(est(2080), currentTarget: 2000))
        #expect(AdaptiveExpenditure.isWorthSuggesting(est(2150), currentTarget: 2000))
        #expect(AdaptiveExpenditure.isWorthSuggesting(est(1850), currentTarget: 2000))
        #expect(AdaptiveExpenditure.rounded(2547) == 2550)
    }
}
