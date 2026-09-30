import Foundation
import Testing
import WellnessModels
@testable import WellnessDomain

@Suite("Progress trends (analytics)")
struct ProgressTrendsTests {
    private let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Jerusalem")!
        return c
    }()
    private func day(_ d: Int, hour: Int = 8) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 9, day: d, hour: hour))!
    }

    // MARK: Body weight

    @Test("empty and single weigh-ins give no change or rate")
    func weightEdgeCases() {
        #expect(BodyWeightProgress.build([]).latest == nil)
        let one = BodyWeightProgress.build([WeightPoint(date: day(1), kg: 80)])
        #expect(one.latest?.kg == 80)
        #expect(one.changeKg == nil)
        #expect(one.weeklyRateKg == nil)
    }

    @Test("change, smoothed trend and weekly rate over two weeks")
    func weightTrend() {
        // 82 → 80 over 14 days, with a noisy spike on day 8.
        var points = (0...14).map { i in WeightPoint(date: day(1 + i), kg: 82 - Double(i) * 2 / 14) }
        points[7] = WeightPoint(date: day(8), kg: 83.5)
        let p = BodyWeightProgress.build(points.shuffled())
        #expect(abs((p.changeKg ?? 0) - (-2)) < 0.001)
        #expect(p.trend.count == 15)
        // The trend dampens the spike well below the raw 83.5.
        #expect(p.trend[7].kg < 82)
        let rate = try! #require(p.weeklyRateKg)
        #expect(rate < -0.5 && rate > -1.2)
    }

    @Test("a span under a week has a change but no weekly rate")
    func shortSpanHasNoRate() {
        let p = BodyWeightProgress.build([WeightPoint(date: day(1), kg: 80), WeightPoint(date: day(4), kg: 79)])
        #expect(p.changeKg == -1)
        #expect(p.weeklyRateKg == nil)
    }

    @Test("goal direction decides whether a change is on track")
    func goalDirection() {
        #expect(WeightGoalDirection(goal: "fat_loss").isOnTrack(changeKg: -0.5))
        #expect(!WeightGoalDirection(goal: "fat_loss").isOnTrack(changeKg: 0.5))
        #expect(WeightGoalDirection(goal: "muscle_gain").isOnTrack(changeKg: 0.4))
        #expect(WeightGoalDirection(goal: "maintenance").isOnTrack(changeKg: -0.8))
        #expect(!WeightGoalDirection(goal: "maintenance").isOnTrack(changeKg: 1.5))
    }

    // MARK: Strength

    private func session(_ id: String, _ date: Date, _ sets: [(String, Int, Double?)], finished: Bool = true) -> WorkoutSession {
        WorkoutSession(
            id: id, startedAt: date, endedAt: finished ? date.addingTimeInterval(3600) : nil,
            sets: sets.enumerated().map { i, s in
                SetEntry(id: "\(id)-\(i)", sessionId: id, exerciseId: s.0, orderIndex: i, reps: s.1, weight: s.2)
            }
        )
    }

    @Test("lift progress: period points, change, and a record against earlier history")
    func liftProgress() {
        let all = [
            session("old", day(1), [("bench", 5, 80)]),                  // before the period: e1RM 93.3
            session("a", day(10), [("bench", 5, 75), ("bench", 8, 70)]),  // top set by e1RM: 70x8 = 88.7
            session("b", day(17), [("bench", 5, 85)]),                   // 85x5 = 99.2 → new record
            session("open", day(18), [("bench", 5, 200)], finished: false), // unfinished: ignored
        ]
        let period = DateInterval(start: cal.startOfDay(for: day(8)), end: cal.startOfDay(for: day(20)))
        let p = LiftProgressBuilder.build(exerciseId: "bench", allSessions: all, period: period)
        #expect(p.points.map(\.topWeightKg) == [70, 85])
        #expect(p.weightChangeKg == 15)
        #expect(p.latest?.reps == 5)
        #expect(p.setsNewRecord)
        #expect(abs((p.bestE1rmBefore ?? 0) - 80 * (1 + 5.0 / 30)) < 0.001)
    }

    @Test("no record when the period doesn't beat earlier history")
    func noRecord() {
        let all = [session("old", day(1), [("row", 5, 100)]), session("a", day(10), [("row", 5, 90)])]
        let period = DateInterval(start: cal.startOfDay(for: day(8)), end: cal.startOfDay(for: day(20)))
        #expect(!LiftProgressBuilder.build(exerciseId: "row", allSessions: all, period: period).setsNewRecord)
    }

    @Test("trained lifts: weighted only, most-trained first, stable ties")
    func trainedLifts() {
        let all = [
            session("a", day(10), [("squat", 5, 100), ("plank", 1, nil)]),
            session("b", day(12), [("squat", 5, 100), ("bench", 5, 60)]),
            session("c", day(13), [("deadlift", 5, 120)]),
        ]
        let period = DateInterval(start: cal.startOfDay(for: day(8)), end: cal.startOfDay(for: day(20)))
        #expect(LiftProgressBuilder.trainedLifts(all, in: period) == ["squat", "bench", "deadlift"])
    }
}
