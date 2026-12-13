import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

// L9. Installed Sunday 1 March 2026 at noon; all dates fixed.

private let installed = at(2026, 3, 1, 12)
private let fresh = RatingPrompt.History(firstSeenAt: installed)

private func ask(
    _ moment: RatingPrompt.Moment = .personalBest, history: RatingPrompt.History = fresh,
    version: String = "1.0", now: Date = at(2026, 3, 5, 12),
    onboarding: Bool = false, workout: Bool = false
) -> Bool {
    RatingPrompt.shouldRequest(moment, history: history, version: version, now: now,
                               isOnboarding: onboarding, isInWorkout: workout)
}

@Suite("Rating prompt policy")
struct RatingPromptTests {

    @Test("never in the first three days after install, from then on yes")
    func quietPeriod() {
        #expect(!ask(now: at(2026, 3, 4, 11, 59)))
        #expect(ask(now: at(2026, 3, 4, 12)))
    }

    @Test("never without a known install day")
    func unknownInstall() {
        #expect(!ask(history: RatingPrompt.History()))
    }

    @Test("never during onboarding or a workout")
    func badMoments() {
        #expect(!ask(onboarding: true))
        #expect(!ask(workout: true))
    }

    @Test("at most once per app version")
    func oncePerVersion() {
        let asked = RatingPrompt.recording(.personalBest, in: fresh, version: "1.0", now: at(2026, 3, 5))
        #expect(!ask(history: asked, version: "1.0", now: at(2026, 6, 5)))
        #expect(ask(history: asked, version: "1.1", now: at(2026, 6, 5)))
    }

    @Test("at most three a year; a request older than a year frees a slot")
    func yearlyCap() {
        var h = fresh
        h = RatingPrompt.recording(.personalBest, in: h, version: "1.0", now: at(2026, 3, 5))
        h = RatingPrompt.recording(.weeklyGoalMet, in: h, version: "1.1", now: at(2026, 5, 5))
        h = RatingPrompt.recording(.personalBest, in: h, version: "1.2", now: at(2026, 7, 5))
        #expect(!ask(history: h, version: "1.3", now: at(2026, 9, 5)))
        // 5 March 2027 is 365 days after the first request.
        #expect(ask(history: h, version: "1.3", now: at(2027, 3, 5, 13)))
        let pruned = RatingPrompt.recording(.personalBest, in: h, version: "1.3", now: at(2027, 3, 5, 13))
        #expect(pruned.requestedAt.count == 3)
        #expect(pruned.lastVersion == "1.3")
    }

    @Test("the logged-days milestone leads to one request only")
    func milestoneOnce() {
        #expect(ask(.loggedDaysMilestone))
        let asked = RatingPrompt.recording(.loggedDaysMilestone, in: fresh, version: "1.0", now: at(2026, 3, 8))
        #expect(asked.celebratedLoggedDays)
        #expect(!ask(.loggedDaysMilestone, history: asked, version: "2.0", now: at(2026, 9, 1)))
        #expect(ask(.personalBest, history: asked, version: "2.0", now: at(2026, 9, 1)))
    }

    @Test("the milestone moment starts at the seventh logged day")
    func milestoneMoment() {
        #expect(RatingPrompt.loggedDaysMoment(loggedDays: 6) == nil)
        #expect(RatingPrompt.loggedDaysMoment(loggedDays: 7) == .loggedDaysMilestone)
        #expect(RatingPrompt.loggedDaysMoment(loggedDays: 30) == .loggedDaysMilestone)
    }

    @Test("a workout's moment: a personal best first, then exactly reaching the week's goal")
    func workoutMoment() {
        let plain = SessionRecap(totalSets: 3, volumeKg: 100, personalBests: [])
        let record = SessionRecap(totalSets: 3, volumeKg: 100, personalBests: ["squat"])
        #expect(RatingPrompt.workoutMoment(recap: record, completedThisWeek: 1, weeklyGoal: 3) == .personalBest)
        #expect(RatingPrompt.workoutMoment(recap: plain, completedThisWeek: 3, weeklyGoal: 3) == .weeklyGoalMet)
        #expect(RatingPrompt.workoutMoment(recap: plain, completedThisWeek: 4, weeklyGoal: 3) == nil)
        #expect(RatingPrompt.workoutMoment(recap: plain, completedThisWeek: 2, weeklyGoal: 3) == nil)
        #expect(RatingPrompt.workoutMoment(recap: plain, completedThisWeek: 1, weeklyGoal: 0) == nil)
    }

    @Test("the week's count covers Sunday to Saturday and counts the finished session once")
    func weekCount() {
        let saturdayBefore = Fixture.session(id: "a", startedAt: at(2026, 3, 7, 18), endedAt: at(2026, 3, 7, 19))
        let sunday = Fixture.session(id: "b", startedAt: at(2026, 3, 8, 9), endedAt: at(2026, 3, 8, 10))
        let open = Fixture.session(id: "c", startedAt: at(2026, 3, 9, 9))
        let finished = Fixture.session(id: "d", startedAt: at(2026, 3, 11, 18), endedAt: at(2026, 3, 11, 19))
        let stale = Fixture.session(id: "d", startedAt: at(2026, 3, 11, 18))
        let count = RatingPrompt.completedInWeek(of: finished, sessions: [saturdayBefore, sunday, open, stale])
        #expect(count == 2)
    }

    @Test("logged days join meals, workouts, sleep and weigh-ins, one per local day")
    func loggedDays() {
        let snapshot = AnalyticsSnapshot(
            nutrition: [
                DailyNutrition(dateInt: dateInt(2026, 3, 2), kcal: 1800, protein: 100, carbs: 200, fat: 60,
                               logged: true, mealCount: 3),
                DailyNutrition(dateInt: dateInt(2026, 3, 3), kcal: 0, protein: 0, carbs: 0, fat: 0,
                               logged: false, mealCount: 0),
            ],
            sessions: [TrainingSession(id: "w", startedAt: at(2026, 3, 2, 18), duration: 3600, sets: [])],
            sleep: [SleepNight(day: at(2026, 3, 4), hours: 7, startedAt: at(2026, 3, 3, 23))],
            weighIns: [WeighIn(day: at(2026, 3, 5, 7), kg: 80)])
        #expect(snapshot.loggedDays().count == 3)
    }
}
