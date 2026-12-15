import Testing
import Foundation
import WellnessModels

@Suite("Watch glance — Smart Stack relevance")
struct WatchGlanceRelevanceTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let hour: TimeInterval = 3600

    private func glance(kcal: Int = 900, kcalGoal: Int = 2000, water: Int? = nil, waterGoal: Int? = nil,
                        fastStart: Date? = nil, fastMinutes: Int? = nil, workoutAt: Date? = nil,
                        updated: Date? = nil) -> WatchGlance {
        WatchGlance(kcal: kcal, kcalGoal: kcalGoal, water: water, waterGoal: waterGoal,
                    fastStartedAt: fastStart, fastTargetMinutes: fastMinutes,
                    nextWorkoutTitle: workoutAt == nil ? nil : "Push", nextWorkoutAt: workoutAt,
                    updatedAt: updated ?? now)
    }

    @Test("calories: under goal 20, met or no goal 10, stale 0")
    func calories() {
        #expect(glance().relevance(of: .calories, at: now) == 20)
        #expect(glance(kcal: 2000).relevance(of: .calories, at: now) == 10)
        #expect(glance(kcalGoal: 0).relevance(of: .calories, at: now) == 10)
        #expect(glance(updated: now - 7 * hour).relevance(of: .calories, at: now) == 0)
    }

    @Test("water: off 0, under goal 30, met 5, no goal 10, stale 0")
    func water() {
        #expect(glance().relevance(of: .water, at: now) == 0)
        #expect(glance(water: 3, waterGoal: 8).relevance(of: .water, at: now) == 30)
        #expect(glance(water: 8, waterGoal: 8).relevance(of: .water, at: now) == 5)
        #expect(glance(water: 3).relevance(of: .water, at: now) == 10)
        #expect(glance(water: 3, waterGoal: 0).relevance(of: .water, at: now) == 10)
        #expect(glance(water: 3, waterGoal: 8, updated: now - 7 * hour).relevance(of: .water, at: now) == 0)
    }

    @Test("fast: none 0, running 60, last hour 90, goal reached 100 — even on a stale glance")
    func fast() {
        #expect(glance().relevance(of: .fast, at: now) == 0)
        #expect(glance(fastStart: now - hour).relevance(of: .fast, at: now) == 60)
        let g = glance(fastStart: now - 10 * hour, fastMinutes: 16 * 60, updated: now - 10 * hour)
        #expect(g.relevance(of: .fast, at: now) == 60)
        #expect(g.relevance(of: .fast, at: now + 5 * hour) == 90)
        #expect(g.relevance(of: .fast, at: now + 6 * hour) == 100)
        #expect(g.relevance(of: .fast, at: now + 8 * hour) == 100)
    }

    @Test("next workout: none or started 0, far 15, within two hours 80")
    func workout() {
        #expect(glance().relevance(of: .nextWorkout, at: now) == 0)
        let g = glance(workoutAt: now + 5 * hour)
        #expect(g.relevance(of: .nextWorkout, at: now) == 15)
        #expect(g.relevance(of: .nextWorkout, at: now + 3 * hour) == 80)
        #expect(g.relevance(of: .nextWorkout, at: now + 5 * hour) == 0)
    }

    @Test("a fast near its goal outranks a workout soon, which outranks the day totals")
    func order() {
        let g = glance(water: 2, waterGoal: 8, fastStart: now - 15.5 * hour, fastMinutes: 16 * 60,
                       workoutAt: now + hour)
        let scores = WatchGlanceTopic.allCases.map { g.relevance(of: $0, at: now) }
        #expect(scores == [20, 30, 90, 80])
    }

    @Test("relevance dates: the fast's final hour and goal, the workout's lead — future only, sorted")
    func dates() {
        let g = glance(fastStart: now - 10 * hour, fastMinutes: 16 * 60, workoutAt: now + 3 * hour)
        #expect(g.relevanceDates(after: now) == [now + hour, now + 5 * hour, now + 6 * hour])
        #expect(g.relevanceDates(after: now + 5.5 * hour) == [now + 6 * hour])
        #expect(glance().relevanceDates(after: now).isEmpty)
        // The lead time already passed: no date for it.
        #expect(glance(workoutAt: now + hour).relevanceDates(after: now).isEmpty)
    }
}
