import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessServices

/// A brand-new user's Home (§25): a profile from onboarding and nothing logged. No
/// widget shows a zero that reads like an error; each empty one says one next action
/// and its tap opens it.
@Suite("Custom Home — first day")
struct HomeFirstDayTests {
    static let kinds = HomeCardKind.allCases.filter { !$0.isCombined && $0 != .quickLog }

    /// Onboarding done: goals from the profile, Apple Health connected, a water goal.
    static let firstDay = HomeWidgetInputs(
        now: referenceNow, hasProfile: true, kcalGoal: 2100, proteinGoal: 130, carbsGoal: 230, fatGoal: 65,
        waterGlasses: 0, waterGoal: 8, healthConnected: true)

    /// Widgets whose own button is the action (add a glass, start a fast): a zero next
    /// to the goal and a "+" is a starting point, not an error.
    static let ownButton: Set<HomeCardKind> = [.water, .fasting]

    @Test("no widget shows a bare zero on a first day", arguments: kinds)
    func noZeros(_ kind: HomeCardKind) {
        let reading = HomeWidgetReading.make(kind, Self.firstDay)
        // An empty widget shows its message, not a number.
        if reading.empty == nil, let value = reading.value {
            if Self.ownButton.contains(kind) {
                #expect(reading.goal != nil, "\(kind) shows \(value) with no goal")
            } else {
                #expect(value != 0, "\(kind) shows 0 on a first day")
            }
        }
    }

    @Test("every empty widget on a first day opens the action it names, or has its own button", arguments: kinds)
    func oneAction(_ kind: HomeCardKind) {
        let reading = HomeWidgetReading.make(kind, Self.firstDay)
        let empty = reading.empty ?? .noData
        let link = HomeWidgetReading.emptyLink(kind, empty)
        // Nothing to do but wait: insights come from a few days of logs, Health data on its own.
        let waits: Set<HomeCardKind> = [.insights, .steps, .activeEnergy, .heartRate]
        if reading.empty == nil {
            #expect(Self.ownButton.contains(kind), "\(kind) shows a reading on a first day")
        } else if Self.ownButton.contains(kind) || waits.contains(kind) {
            #expect(link == nil, "\(kind) has a button or nothing to do, yet links to \(String(describing: link))")
        } else {
            #expect(link != nil, "\(kind) is empty (\(empty)) with nowhere to go")
        }
    }

    @Test("the first-day prompts and where they go")
    func prompts() {
        let r = { (kind: HomeCardKind) in HomeWidgetReading.make(kind, Self.firstDay) }
        for kind in [HomeCardKind.calories, .protein, .carbs, .fat] {
            #expect(r(kind).empty == .nothingEaten)
            #expect(HomeWidgetReading.emptyLink(kind, .nothingEaten) == .newMeal)
        }
        #expect(r(.workoutsStat).empty == .noWorkouts)
        #expect(r(.streak).empty == .noStreak)
        #expect(HomeWidgetReading.emptyLink(.streak, .noStreak) == .workouts)
        #expect(r(.nextWorkout).empty == .nothingPlanned)
        #expect(HomeWidgetReading.emptyLink(.nextWorkout, .nothingPlanned) == .calendar)
        #expect(HomeWidgetReading.emptyLink(.lastNightSleep, .noData) == .sleep)
        #expect(HomeWidgetReading.emptyLink(.weightStat, .noData) == .weighIn)
        #expect(HomeWidgetReading.emptyLink(.weightTrend, .noWeighIns) == .weighIn)
    }

    @Test("a day not started yet, in a week with meals and workouts, still shows its true zero")
    func laterDays() {
        var week = Self.firstDay
        week.dailyKcal = [1900, 2100, 0, 2000, 1800, 2200, 0]
        week.dailySessions = [1, 0, 0, 1, 0, 0, 0]
        let calories = HomeWidgetReading.make(.calories, week)
        #expect(calories.empty == nil)
        #expect(calories.value == 0 && calories.goal == 2100)
        let workouts = HomeWidgetReading.make(.workoutsStat, week)
        #expect(workouts.empty == nil && workouts.value == 0)
        // A streak of zero is never shown: it's the prompt to start one.
        #expect(HomeWidgetReading.make(.streak, week).empty == .noStreak)
    }

    @Test("without a profile, nutrition asks for one before anything else")
    func noProfile() {
        var none = Self.firstDay
        none.hasProfile = false
        #expect(HomeWidgetReading.make(.calories, none).empty == .noProfile)
    }
}
