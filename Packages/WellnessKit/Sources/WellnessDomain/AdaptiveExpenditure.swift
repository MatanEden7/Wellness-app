import Foundation
import WellnessModels

/// What the user actually burns, from what they ate and how their weight moved.
public struct EnergyEstimate: Hashable, Sendable {
    /// Estimated total daily energy expenditure, kcal.
    public var tdee: Double
    /// Mean intake over the logged days used, kcal.
    public var averageIntake: Double
    /// Trend weight change per week, kg (negative = losing).
    public var weeklyWeightChangeKg: Double
    public var loggedDays: Int
    public var weighIns: Int
    /// The profile goal applied to `tdee`, with the same safety gates as setup.
    public var suggestedCalories: Double
}

/// Adaptive expenditure: intake minus the energy stored or lost as body weight.
///
/// The formula targets from setup (Mifflin-St Jeor × activity) are often off by
/// 10–20% for a given person. Four weeks of logged intake against the weight
/// trend measures the real number, so the target can follow the person.
public enum AdaptiveExpenditure {
    public static let windowDays = 28
    /// Fewer logged days than this and the intake average is a guess.
    public static let minLoggedDays = 14
    /// Fewer weigh-ins, or a shorter span between first and last, and the trend is noise.
    public static let minWeighIns = 4
    public static let minWeighInSpanDays = 14
    /// Energy in one kg of body-weight change (mixed fat and lean tissue).
    public static let kcalPerKg = 7700.0
    /// A day logged under this share of the formula TDEE is treated as incomplete
    /// logging, not fasting: it would drag the estimate down.
    public static let incompleteDayShare = 0.4
    /// Estimates outside this band mean bad input, not a real metabolism.
    public static let plausibleTDEE: ClosedRange<Double> = 1000...6000

    public static func estimate(
        meals: [Meal], weighIns: [BodyWeightEntry], profile: UserProfile,
        now: Date, calendar: Calendar = .current
    ) -> EnergyEstimate? {
        let today = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        guard let start = calendar.date(byAdding: .day, value: -windowDays, to: end) else { return nil }
        let startInt = DateHelpers.dateToInt(start)
        let todayInt = DateHelpers.dateToInt(today)

        // Today is still being logged, so only finished days count.
        var perDay: [Int: Double] = [:]
        for meal in meals where meal.date >= startInt && meal.date < todayInt {
            perDay[meal.date, default: 0] += meal.totalKcal
        }
        let floor = profile.tdee * incompleteDayShare
        let days = perDay.values.filter { $0 >= floor }
        guard days.count >= minLoggedDays else { return nil }
        let intake = days.reduce(0, +) / Double(days.count)

        let points = weighIns
            .filter { $0.recordedAt >= start && $0.recordedAt < end }
            .sorted { $0.recordedAt < $1.recordedAt }
        guard points.count >= minWeighIns,
              let first = points.first?.recordedAt, let last = points.last?.recordedAt,
              last.timeIntervalSince(first) >= Double(minWeighInSpanDays) * 86_400,
              let slopePerDay = slope(points.map { ($0.recordedAt.timeIntervalSince(first) / 86_400, $0.kg) })
        else { return nil }

        let tdee = intake - slopePerDay * kcalPerKg
        guard plausibleTDEE.contains(tdee) else { return nil }

        let suggested = SetupEngine.calculateCalorieTarget(
            tdee: tdee, goal: profile.goal, sex: profile.sex, ageYears: profile.ageYears,
            bmi: SetupEngine.bmi(weightKg: points.last?.kg ?? profile.weightKg, heightCm: profile.heightCm))
        return EnergyEstimate(
            tdee: tdee, averageIntake: intake, weeklyWeightChangeKg: slopePerDay * 7,
            loggedDays: days.count, weighIns: points.count, suggestedCalories: suggested)
    }

    /// Whether `estimate` differs enough from the current target to bring up.
    /// Small gaps are within day-to-day noise and not worth a prompt.
    public static func isWorthSuggesting(_ estimate: EnergyEstimate, currentTarget: Double) -> Bool {
        let gap = abs(estimate.suggestedCalories - currentTarget)
        return gap >= max(100, currentTarget * 0.05)
    }

    /// The target rounded to a tidy number for display and for saving.
    public static func rounded(_ kcal: Double) -> Double { (kcal / 10).rounded() * 10 }

    /// Least-squares slope of y over x.
    static func slope(_ pts: [(x: Double, y: Double)]) -> Double? {
        guard pts.count >= 2 else { return nil }
        let n = Double(pts.count)
        let mx = pts.map(\.x).reduce(0, +) / n
        let my = pts.map(\.y).reduce(0, +) / n
        let sxx = pts.reduce(0) { $0 + ($1.x - mx) * ($1.x - mx) }
        guard sxx > 0 else { return nil }
        return pts.reduce(0) { $0 + ($1.x - mx) * ($1.y - my) } / sxx
    }
}
