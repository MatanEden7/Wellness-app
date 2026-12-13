import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

/// Fixed data over the twelve weeks ending `referenceNow` (10 March 2026).
private let cal = Calendar.wellnessGregorian

private func daysAgo(_ n: Int, hour: Int = 18) -> Date {
    let base = at(2026, 3, 10, hour)
    return cal.date(byAdding: .day, value: -n, to: base)!
}

/// One squat workout whose top set is `kg` for one rep (so its e1RM is `kg`).
private func squat(_ id: String, _ day: Date, _ kg: Double, exercise: String = "squat") -> TrainingSession {
    TrainingSession(id: id, startedAt: day, duration: 3_600,
                    sets: [TrainingSet(exerciseId: exercise, reps: 1, weightKg: kg)])
}

private func night(endingBefore day: Date, hours: Double) -> SleepNight {
    let end = cal.date(bySettingHour: 7, minute: 0, second: 0, of: day)!
    return SleepNight(day: end, hours: hours, startedAt: end.addingTimeInterval(-hours * 3_600))
}

private func nutritionDay(_ n: Int, protein: Double, kcal: Double = 2_000, meals: Int = 3) -> DailyNutrition {
    DailyNutrition(dateInt: DateHelpers.dateToInt(daysAgo(n)), kcal: kcal, protein: protein,
                   carbs: 200, fat: 60, logged: true, mealCount: meals)
}

private func find(_ snapshot: AnalyticsSnapshot, _ targets: GoalTargets = GoalTargets()) -> [Insight] {
    DeepInsights.find(snapshot: snapshot, targets: targets, now: referenceNow, calendar: cal)
}

private func kinds(_ insights: [Insight]) -> [InsightKind] { insights.map(\.kind) }

@Suite("Deep insights (I-7) — twelve-week patterns across areas")
struct DeepInsightsTests {
    // MARK: Sleep vs. training

    /// Workouts every 5 days from day 80 back to day 5; good nights before the even
    /// ones (top set 110), short nights before the odd ones (100).
    private func sleepSnapshot(goodTop: Double = 110, shortTop: Double = 100, count: Int = 16) -> AnalyticsSnapshot {
        var sessions: [TrainingSession] = []
        var sleep: [SleepNight] = []
        for i in 0..<count {
            let day = daysAgo(80 - i * 5)
            let good = i % 2 == 0
            sessions.append(squat("s\(i)", day, good ? goodTop : shortTop))
            sleep.append(night(endingBefore: day, hours: good ? 8 : 5.5))
        }
        return AnalyticsSnapshot(sessions: sessions, sleep: sleep)
    }

    @Test("workouts after a good night tend to be stronger: reported with the lift")
    func sleepPerformanceFound() throws {
        let found = try #require(find(sleepSnapshot()).first { $0.kind == .sleepPerformance })
        #expect(found.tone == .neutral)
        #expect(found.value(.hours) == 7)          // 7 h, below the default 8 h goal
        #expect(abs(found.value(.lift) - 0.1) < 0.001)
    }

    @Test("a lower sleep goal sets the good-night threshold")
    func sleepThresholdFollowsLowGoal() throws {
        let found = try #require(find(sleepSnapshot(), GoalTargets(sleepGoalHours: 6.5))
            .first { $0.kind == .sleepPerformance })
        #expect(found.value(.hours) == 6.5)
    }

    @Test("silent when short sleep comes out ahead, the gap is small, or one side is thin")
    func sleepPerformanceSilent() {
        #expect(!kinds(find(sleepSnapshot(goodTop: 100, shortTop: 110))).contains(.sleepPerformance))
        #expect(!kinds(find(sleepSnapshot(goodTop: 102, shortTop: 100))).contains(.sleepPerformance))
        // 7 workouts: 4 good, 3 short.
        #expect(!kinds(find(sleepSnapshot(count: 7))).contains(.sleepPerformance))
    }

    @Test("needs eight weeks of data, not just enough workouts")
    func sleepPerformanceNeedsSpan() {
        var sessions: [TrainingSession] = []
        var sleep: [SleepNight] = []
        for i in 0..<10 {                       // 10 workouts within 30 days
            let day = daysAgo(30 - i * 3)
            sessions.append(squat("s\(i)", day, i % 2 == 0 ? 110 : 100))
            sleep.append(night(endingBefore: day, hours: i % 2 == 0 ? 8 : 5))
        }
        #expect(!kinds(find(AnalyticsSnapshot(sessions: sessions, sleep: sleep))).contains(.sleepPerformance))
    }

    // MARK: Protein vs. strength

    /// 40 complete days over 80 days, and squat sessions rising from `first` to `second`.
    private func proteinSnapshot(protein: Double, first: Double, second: Double, meals: Int = 3,
                                 kcal: Double = 2_000) -> AnalyticsSnapshot {
        let days = (0..<40).map { nutritionDay(2 + $0 * 2, protein: protein, kcal: kcal, meals: meals) }
        let sessions = (0..<8).map { i in
            squat("p\(i)", daysAgo(80 - i * 10), i < 4 ? first : second)
        }
        return AnalyticsSnapshot(nutrition: days, sessions: sessions)
    }

    @Test("protein reached on most complete days with rising top sets: a positive insight")
    func proteinStrengthMet() throws {
        let targets = GoalTargets(calorieGoal: 2_000, proteinGoal: 150)
        let found = try #require(find(proteinSnapshot(protein: 150, first: 100, second: 110), targets)
            .first { $0.kind == .proteinStrength })
        #expect(found.tone == .positive)
        #expect(found.subjectId == "met")
        #expect(found.value(.share) == 1)
        #expect(abs(found.value(.change) - 0.1) < 0.001)
        #expect(found.value(.weeks) == 12)
    }

    @Test("protein mostly short with flat top sets: a gentle neutral nudge")
    func proteinStrengthShort() throws {
        let targets = GoalTargets(calorieGoal: 2_000, proteinGoal: 150)
        let found = try #require(find(proteinSnapshot(protein: 90, first: 100, second: 100), targets)
            .first { $0.kind == .proteinStrength })
        #expect(found.tone == .neutral)
        #expect(found.subjectId == "short")
        #expect(found.value(.actual) == 90)
        #expect(found.value(.goal) == 150)
    }

    @Test("partly logged days never count, and mixed signals say nothing")
    func proteinStrengthSilent() {
        let targets = GoalTargets(calorieGoal: 2_000, proteinGoal: 150)
        // One meal and 300 kcal: incomplete, so no protein days at all.
        #expect(!kinds(find(proteinSnapshot(protein: 40, first: 100, second: 100, meals: 1, kcal: 300), targets))
            .contains(.proteinStrength))
        // Protein reached but strength flat: nothing to connect.
        #expect(!kinds(find(proteinSnapshot(protein: 150, first: 100, second: 100), targets))
            .contains(.proteinStrength))
        // No protein goal.
        #expect(!kinds(find(proteinSnapshot(protein: 150, first: 100, second: 110))).contains(.proteinStrength))
    }

    // MARK: Training consistency vs. body weight

    /// Twelve seven-day blocks from the window's start. Even blocks: 3 workouts and
    /// `consistentDrop` kg lost; odd blocks: 1 workout and no change.
    private func weightSnapshot(consistentDrop: Double = 0.5, gain: Bool = false) -> AnalyticsSnapshot {
        let start = DeepInsights.window(now: referenceNow, calendar: cal).start
        var weight = 80.0
        var sessions: [TrainingSession] = []
        var weighIns: [WeighIn] = []
        for block in 0..<12 {
            let consistent = block % 2 == 0
            let workouts = consistent ? 3 : 1
            for k in 0..<workouts {
                let day = cal.date(byAdding: .day, value: block * 7 + k * 2, to: start)!.addingTimeInterval(18 * 3_600)
                sessions.append(squat("w\(block)-\(k)", day, 100))
            }
            if consistent && block > 0 { weight += gain ? consistentDrop : -consistentDrop }
            let weighDay = cal.date(byAdding: .day, value: block * 7 + 6, to: start)!.addingTimeInterval(7 * 3_600)
            weighIns.append(WeighIn(day: weighDay, kg: weight))
        }
        return AnalyticsSnapshot(sessions: sessions, weighIns: weighIns)
    }

    @Test("weeks with the planned workouts move weight toward the goal faster")
    func consistencyWeightFound() throws {
        let targets = GoalTargets(trainingDaysPerWeek: 3, profileGoal: "fat_loss")
        let found = try #require(find(weightSnapshot(), targets).first { $0.kind == .consistencyWeight })
        #expect(found.tone == .positive)
        #expect(found.value(.days) == 3)
        #expect(abs(found.value(.rate) - 0.5) < 0.001)
        // Muscle gain reads the other way.
        let gain = GoalTargets(trainingDaysPerWeek: 3, profileGoal: "muscle_gain")
        #expect(kinds(find(weightSnapshot(gain: true), gain)).contains(.consistencyWeight))
    }

    @Test("silent for maintenance, and never praises losing more than 1% a week")
    func consistencyWeightSilent() {
        #expect(!kinds(find(weightSnapshot(), GoalTargets(trainingDaysPerWeek: 3))).contains(.consistencyWeight))
        let loss = GoalTargets(trainingDaysPerWeek: 3, profileGoal: "fat_loss")
        #expect(!kinds(find(weightSnapshot(consistentDrop: 1.5), loss)).contains(.consistencyWeight))
        // Moving away from the goal is not reported either.
        #expect(!kinds(find(weightSnapshot(gain: true), loss)).contains(.consistencyWeight))
    }

    // MARK: Best training time / day

    @Test("evening workouts consistently stronger: the best time of day")
    func bestTrainingTimeFound() throws {
        // Every 6 days, alternating evening (110) and morning (100): weekdays rotate.
        let sessions = (0..<14).map { i in
            squat("t\(i)", daysAgo(80 - i * 6, hour: i % 2 == 0 ? 19 : 8), i % 2 == 0 ? 110 : 100)
        }
        let found = find(AnalyticsSnapshot(sessions: sessions))
        let best = try #require(found.first { $0.kind == .bestTrainingTime })
        #expect(best.subjectId == TrainingTimeSlot.evening.rawValue)
        #expect(abs(best.value(.lift) - 0.1) < 0.001)
        #expect(!kinds(found).contains(.bestTrainingDay))
    }

    @Test("one weekday consistently stronger at the same hour: the best day")
    func bestTrainingDayFound() throws {
        // Weekly pairs at the same hour: day 79 and day 76 back, so two fixed weekdays.
        var sessions: [TrainingSession] = []
        for w in 0..<10 {
            sessions.append(squat("a\(w)", daysAgo(79 - w * 7), 110))
            sessions.append(squat("b\(w)", daysAgo(76 - w * 7), 100))
        }
        let found = find(AnalyticsSnapshot(sessions: sessions))
        let best = try #require(found.first { $0.kind == .bestTrainingDay })
        #expect(Int(best.value(.weekday)) == cal.component(.weekday, from: daysAgo(79)))
        #expect(!kinds(found).contains(.bestTrainingTime))
    }

    @Test("time slots split at noon and five")
    func timeSlots() {
        #expect(TrainingTimeSlot(hour: 6) == .morning)
        #expect(TrainingTimeSlot(hour: 12) == .afternoon)
        #expect(TrainingTimeSlot(hour: 16) == .afternoon)
        #expect(TrainingTimeSlot(hour: 17) == .evening)
    }

    // MARK: Window and ranking

    @Test("data before the twelve-week window is ignored")
    func outsideWindowIgnored() {
        let old = sleepSnapshot()
        let shifted = AnalyticsSnapshot(
            sessions: old.sessions.map { var s = $0; s.startedAt -= 90 * 86_400; return s },
            sleep: old.sleep.map { var n = $0; n.day -= 90 * 86_400; return n })
        #expect(find(shifted).isEmpty)
        #expect(find(AnalyticsSnapshot()).isEmpty)
    }

    @Test("deep insights join the card only when a deep snapshot is passed (the FF)")
    func recentInsightsGate() {
        let snapshot = sleepSnapshot()
        let off = RecentInsights.compute(snapshot: snapshot, targets: GoalTargets(), now: referenceNow, calendar: cal)
        #expect(!kinds(off).contains(.sleepPerformance))
        let on = RecentInsights.compute(snapshot: snapshot, targets: GoalTargets(), now: referenceNow, calendar: cal,
                                        deepSnapshot: snapshot)
        #expect(kinds(on).contains(.sleepPerformance))
    }

    @Test("a dismissed deep insight is hidden for the cooldown like any other")
    func deepInsightDismissed() throws {
        let snapshot = sleepSnapshot()
        let on = RecentInsights.compute(snapshot: snapshot, targets: GoalTargets(), now: referenceNow, calendar: cal,
                                        deepSnapshot: snapshot)
        let insight = try #require(on.first { $0.kind == .sleepPerformance })
        var dismissals = InsightDismissals()
        dismissals.dismiss(insight, now: referenceNow)
        let hidden = RecentInsights.compute(snapshot: snapshot, targets: GoalTargets(), now: referenceNow,
                                            calendar: cal, dismissals: dismissals, deepSnapshot: snapshot)
        #expect(!kinds(hidden).contains(.sleepPerformance))
        let later = referenceNow.addingTimeInterval(InsightDismissals.cooldown + 1)
        let back = RecentInsights.compute(snapshot: snapshot, targets: GoalTargets(), now: later, calendar: cal,
                                          dismissals: dismissals, deepSnapshot: snapshot)
        #expect(kinds(back).contains(.sleepPerformance))
    }

    @Test("a positive deep insight leads the card over warnings")
    func positiveDeepLeads() {
        let found = [
            Insight(kind: .plateau, tone: .warning, priority: 70),
            Insight(kind: .proteinStrength, tone: .positive, subjectId: "met", priority: 80),
            Insight(kind: .sleepPerformance, tone: .neutral, priority: 58),
        ]
        #expect(rankInsights(found).first?.kind == .proteinStrength)
    }
}
