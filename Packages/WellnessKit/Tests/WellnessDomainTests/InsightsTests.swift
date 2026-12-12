import Testing
import Foundation
import WellnessModels
@testable import WellnessDomain

@Suite("Insights")
struct InsightsTests {
    private let now = sundayMorning
    private var local: Calendar { localCalendar }

    @Test func sleepDebtDoesNotFireForPeopleWhoDontTrackSleep() {
        let view = snapshotView(AnalyticsSnapshot(), targets: GoalTargets(trainingDaysPerWeek: 3, tracksSleep: false))
        #expect(!generateInsights(view).contains { $0.kind == .sleepDebt })
    }

    @Test func neglectedMuscleIgnoresTheUnlabelledBucket() {
        let d = local.startOfDay(for: now)
        let exercises = [
            "a": ExerciseRef(id: "a", name: "A", primaryMuscle: "Chest"),
            "b": ExerciseRef(id: "b", name: "B", primaryMuscle: "Back"),
            "c": ExerciseRef(id: "c", name: "C", primaryMuscle: "Quads"),
            "u": ExerciseRef(id: "u", name: "U", primaryMuscle: nil),
        ]
        func sets(_ id: String, _ n: Int) -> [TrainingSet] { (0..<n).map { _ in TrainingSet(exerciseId: id, reps: 8, weightKg: 50) } }
        let session = TrainingSession(id: "s", startedAt: d, duration: 3600,
                                      sets: sets("a", 20) + sets("b", 20) + sets("c", 20) + sets("u", 1))
        let view = snapshotView(AnalyticsSnapshot(sessions: [session], exercises: exercises))
        let neglected = generateInsights(view).first { $0.kind == .neglectedMuscle }
        #expect(neglected?.subjectId != Aggregators.unlabelledMuscle)
    }

    @Test func volumeDropIgnoresAnInProgressTrailingBucket() {
        // Three full weeks of steady volume, then a partial current week with little so far.
        let end = local.date(byAdding: .day, value: 1, to: local.startOfDay(for: now))! // now is a Sunday
        let weekStart = local.startOfDay(for: now)
        var sessions: [TrainingSession] = []
        for w in 1...3 {
            let d = local.date(byAdding: .day, value: -7 * w + 1, to: weekStart)!
            sessions.append(TrainingSession(id: "w\(w)", startedAt: d, duration: 3600,
                                            sets: [TrainingSet(exerciseId: "x", reps: 10, weightKg: 100)]))
        }
        sessions.append(TrainingSession(id: "cur", startedAt: weekStart, duration: 600,
                                        sets: [TrainingSet(exerciseId: "x", reps: 1, weightKg: 10)]))
        let start = local.date(byAdding: .day, value: -28, to: end)!
        let view = AnalyticsView.compute(
            range: DateRange(start, end), bucket: .week, targets: GoalTargets(),
            snapshot: AnalyticsSnapshot(sessions: sessions)
        )
        #expect(!generateInsights(view).contains { $0.kind == .volumeDrop })
    }

    // MARK: - Each rule: a case that fires and a near-miss that does not

    /// `offset` days before the Sunday `now` falls on, at local midnight (0 = that Sunday).
    private func day(_ offset: Int) -> Date {
        local.date(byAdding: .day, value: -offset, to: local.startOfDay(for: now))!
    }

    private func nutrition(_ offset: Int, kcal: Double = 2000, protein: Double = 100) -> DailyNutrition {
        DailyNutrition(dateInt: DateHelpers.dateToInt(day(offset)), kcal: kcal, protein: protein,
                       carbs: 200, fat: 60, logged: true)
    }

    /// The insight of `kind` the rules produce for `view`, if any.
    private func insight(_ kind: InsightKind, in view: AnalyticsView) -> Insight? {
        generateInsights(view).first { $0.kind == kind }
    }

    private func session(_ id: String, daysAgo: Int, sets: [TrainingSet]) -> TrainingSession {
        TrainingSession(id: id, startedAt: day(daysAgo).addingTimeInterval(10 * 3600), duration: 3600, sets: sets)
    }

    @Test("protein shortfall fires when the last week's average is under 85% of the goal")
    func proteinShortfallFires() throws {
        let days = (0..<7).map { nutrition($0, protein: 100) }
        let view = snapshotView(AnalyticsSnapshot(nutrition: days), targets: GoalTargets(proteinGoal: 150))
        let found = try #require(insight(.proteinShortfall, in: view))
        #expect(found.tone == .warning && found.priority == 70)
        #expect(found.values["actual"] == 100 && found.values["goal"] == 150)
    }

    @Test("protein shortfall stays quiet at 85% of the goal, with one logged day, or with no goal")
    func proteinShortfallNearMisses() {
        let atThreshold = (0..<7).map { nutrition($0, protein: 127.5) }   // exactly 0.85 * 150
        let goal = GoalTargets(proteinGoal: 150)
        #expect(insight(.proteinShortfall, in: snapshotView(AnalyticsSnapshot(nutrition: atThreshold), targets: goal)) == nil)
        let oneDay = [nutrition(0, protein: 20)]
        #expect(insight(.proteinShortfall, in: snapshotView(AnalyticsSnapshot(nutrition: oneDay), targets: goal)) == nil,
                "a single logged day is not a trend")
        let low = (0..<7).map { nutrition($0, protein: 100) }
        #expect(insight(.proteinShortfall, in: snapshotView(AnalyticsSnapshot(nutrition: low))) == nil, "no goal set")
    }

    @Test("calorie drift fires 15% either side of the goal and reports the direction",
          arguments: [(1500.0, -1.0), (1700.0, -1.0), (2300.0, 1.0), (2500.0, 1.0)])
    func calorieDriftFires(kcal: Double, direction: Double) throws {
        let days = (0..<7).map { nutrition($0, kcal: kcal) }
        let view = snapshotView(AnalyticsSnapshot(nutrition: days), targets: GoalTargets(calorieGoal: 2000))
        let found = try #require(insight(.calorieDrift, in: view))
        #expect(found.tone == .neutral && found.priority == 50)
        #expect(found.values["direction"] == direction)
        #expect(found.values["actual"] == kcal && found.values["goal"] == 2000)
    }

    @Test("calorie drift stays quiet inside the 15% band and with under three logged days",
          arguments: [1701.0, 2000.0, 2299.0])
    func calorieDriftNearMisses(kcal: Double) {
        let days = (0..<7).map { nutrition($0, kcal: kcal) }
        let view = snapshotView(AnalyticsSnapshot(nutrition: days), targets: GoalTargets(calorieGoal: 2000))
        #expect(insight(.calorieDrift, in: view) == nil)
    }

    @Test("calorie drift needs three logged days")
    func calorieDriftNeedsThreeDays() {
        let two = [nutrition(0, kcal: 900), nutrition(1, kcal: 900)]
        let view = snapshotView(AnalyticsSnapshot(nutrition: two), targets: GoalTargets(calorieGoal: 2000))
        #expect(insight(.calorieDrift, in: view) == nil)
    }

    @Test("volume drop fires when the latest bucket is under 70% of the earlier average")
    func volumeDropFires() throws {
        let steady = (1...13).map { session("s\($0)", daysAgo: $0, sets: [TrainingSet(exerciseId: "x", reps: 10, weightKg: 100)]) }
        let latest = session("now", daysAgo: 0, sets: [TrainingSet(exerciseId: "x", reps: 3, weightKg: 100)])  // 300 vs 1000
        let view = snapshotView(AnalyticsSnapshot(sessions: steady + [latest]))
        let found = try #require(insight(.volumeDrop, in: view))
        #expect(found.tone == .warning && found.priority == 65)
        #expect(abs((found.values["drop"] ?? 0) - 0.7) < 1e-9)
    }

    @Test("volume drop stays quiet at 70% of baseline, and with fewer than three buckets")
    func volumeDropNearMisses() {
        let steady = (1...13).map { session("s\($0)", daysAgo: $0, sets: [TrainingSet(exerciseId: "x", reps: 10, weightKg: 100)]) }
        let seventy = session("now", daysAgo: 0, sets: [TrainingSet(exerciseId: "x", reps: 7, weightKg: 100)])  // 700 = 0.7 * 1000
        #expect(insight(.volumeDrop, in: snapshotView(AnalyticsSnapshot(sessions: steady + [seventy]))) == nil)
        let two = [steady[0], session("now", daysAgo: 0, sets: [TrainingSet(exerciseId: "x", reps: 1, weightKg: 10)])]
        #expect(insight(.volumeDrop, in: snapshotView(AnalyticsSnapshot(sessions: two))) == nil)
    }

    private func night(_ offset: Int, hours: Double) -> SleepNight {
        SleepNight(day: day(offset), hours: hours, startedAt: day(offset).addingTimeInterval(-3600))
    }

    @Test("sleep debt fires when three of the last seven nights miss the goal")
    func sleepDebtFires() throws {
        let tracked = GoalTargets(sleepGoalHours: 8, tracksSleep: true)
        // Nights 0-3 are 8 h; nights 4-6 are not logged at all.
        let nights = (0...3).map { night($0, hours: 8) }
        let found = try #require(insight(.sleepDebt, in: snapshotView(AnalyticsSnapshot(sleep: nights), targets: tracked)))
        #expect(found.tone == .warning && found.priority == 55)
        #expect(found.values["nights"] == 3 && found.values["goal"] == 8)
    }

    @Test("sleep debt stays quiet at two short nights, and 7.5 h still meets an 8 h goal")
    func sleepDebtNearMisses() {
        let tracked = GoalTargets(sleepGoalHours: 8, tracksSleep: true)
        let twoShort = (0...4).map { night($0, hours: 8) }
        #expect(insight(.sleepDebt, in: snapshotView(AnalyticsSnapshot(sleep: twoShort), targets: tracked)) == nil)
        let halfHourShort = (0...6).map { night($0, hours: 7.5) }
        #expect(insight(.sleepDebt, in: snapshotView(AnalyticsSnapshot(sleep: halfHourShort), targets: tracked)) == nil,
                "the goal is met within half an hour")
    }

    @Test("sleep debt needs a full week of days to judge")
    func sleepDebtNeedsAWeek() {
        // Five days with no sleep logged at all would be five short nights, but it is too early to say.
        let tracked = GoalTargets(sleepGoalHours: 8, tracksSleep: true)
        #expect(insight(.sleepDebt, in: snapshotView(AnalyticsSnapshot(), targets: tracked, days: 5)) == nil)
        #expect(insight(.sleepDebt, in: snapshotView(AnalyticsSnapshot(), targets: tracked, days: 7)) != nil)
    }

    @Test("a seven-day streak of perfect days is a consistency win")
    func consistencyWinFires() throws {
        let days = (0..<7).map { nutrition($0, protein: 150) }
        let view = snapshotView(AnalyticsSnapshot(nutrition: days), targets: GoalTargets(proteinGoal: 150))
        let found = try #require(insight(.consistencyWin, in: view))
        #expect(found.tone == .positive && found.priority == 85)
        #expect(found.values["days"] == 7)
    }

    @Test("six perfect days, or seven with a miss in the middle, is not a win yet")
    func consistencyWinNearMisses() {
        let goal = GoalTargets(proteinGoal: 150)
        let six = (0..<6).map { nutrition($0, protein: 150) }
        #expect(insight(.consistencyWin, in: snapshotView(AnalyticsSnapshot(nutrition: six), targets: goal)) == nil)
        var broken = (0..<7).map { nutrition($0, protein: 150) }
        broken[3] = nutrition(3, protein: 10)
        #expect(insight(.consistencyWin, in: snapshotView(AnalyticsSnapshot(nutrition: broken), targets: goal)) == nil,
                "the streak counts back from today and stops at the miss")
    }

    @Test("a barely trained muscle is called out once enough sets are logged")
    func neglectedMuscleFires() throws {
        // Free-text muscle names (not the app's vocabulary), so untrained major
        // muscles aren't added at 0 — that case has its own test (L6).
        let exercises = [
            "a": ExerciseRef(id: "a", name: "A", primaryMuscle: "Push"),
            "b": ExerciseRef(id: "b", name: "B", primaryMuscle: "Pull"),
            "c": ExerciseRef(id: "c", name: "C", primaryMuscle: "Legs"),
            "d": ExerciseRef(id: "d", name: "D", primaryMuscle: "Calves"),
        ]
        func sets(_ id: String, _ n: Int) -> [TrainingSet] { (0..<n).map { _ in TrainingSet(exerciseId: id, reps: 8, weightKg: 50) } }
        // 62 labelled sets; 20 each for three muscles, 2 for calves (2 <= 62 / 20).
        let s = session("s", daysAgo: 0, sets: sets("a", 20) + sets("b", 20) + sets("c", 20) + sets("d", 2))
        let found = try #require(insight(.neglectedMuscle, in: snapshotView(AnalyticsSnapshot(sessions: [s], exercises: exercises))))
        #expect(found.subjectId == "Calves")
        #expect(found.values["sets"] == 2)
        #expect(found.tone == .neutral && found.priority == 40)
    }

    @Test("a big muscle never trained is the one called out (L6)")
    func untrainedMajorMuscleFires() throws {
        let exercises = [
            "a": ExerciseRef(id: "a", name: "A", primaryMuscle: "חזה"),
            "b": ExerciseRef(id: "b", name: "B", primaryMuscle: "Back"),
            "c": ExerciseRef(id: "c", name: "C", primaryMuscle: "Shoulders"),
            "d": ExerciseRef(id: "d", name: "D", primaryMuscle: "Quads"),
            "e": ExerciseRef(id: "e", name: "E", primaryMuscle: "Hamstrings"),
        ]
        func sets(_ id: String, _ n: Int) -> [TrainingSet] { (0..<n).map { _ in TrainingSet(exerciseId: id, reps: 8, weightKg: 50) } }
        // Glutes: 0 sets, the only major muscle missing.
        let s = session("s", daysAgo: 0, sets: sets("a", 10) + sets("b", 10) + sets("c", 10) + sets("d", 10) + sets("e", 10))
        let found = try #require(insight(.neglectedMuscle, in: snapshotView(AnalyticsSnapshot(sessions: [s], exercises: exercises))))
        #expect(found.subjectId == "glutes")
        #expect(found.values["sets"] == 0)
    }

    @Test("a muscle just above one twentieth of the sets, or a thin log, is not neglect")
    func neglectedMuscleNearMisses() {
        // Free-text muscle names (not the app's vocabulary), so untrained major
        // muscles aren't added at 0 — that case has its own test (L6).
        let exercises = [
            "a": ExerciseRef(id: "a", name: "A", primaryMuscle: "Push"),
            "b": ExerciseRef(id: "b", name: "B", primaryMuscle: "Pull"),
            "c": ExerciseRef(id: "c", name: "C", primaryMuscle: "Legs"),
            "d": ExerciseRef(id: "d", name: "D", primaryMuscle: "Calves"),
        ]
        func sets(_ id: String, _ n: Int) -> [TrainingSet] { (0..<n).map { _ in TrainingSet(exerciseId: id, reps: 8, weightKg: 50) } }
        let above = session("s", daysAgo: 0, sets: sets("a", 20) + sets("b", 20) + sets("c", 20) + sets("d", 4))  // 4 > 64 / 20
        #expect(insight(.neglectedMuscle, in: snapshotView(AnalyticsSnapshot(sessions: [above], exercises: exercises))) == nil)
        let thin = session("t", daysAgo: 0, sets: sets("a", 10) + sets("b", 10) + sets("c", 1))   // under 30 sets in all
        #expect(insight(.neglectedMuscle, in: snapshotView(AnalyticsSnapshot(sessions: [thin], exercises: exercises))) == nil)
    }

    private func bench(_ id: String, daysAgo: Int, kg: Double) -> TrainingSession {
        session(id, daysAgo: daysAgo, sets: [TrainingSet(exerciseId: "bench", reps: 5, weightKg: kg)])
    }

    @Test("three sessions at one weight over two weeks is a plateau")
    func plateauFires() throws {
        let sessions = [bench("a", daysAgo: 14, kg: 100), bench("b", daysAgo: 7, kg: 100), bench("c", daysAgo: 0, kg: 100)]
        let found = try #require(insight(.plateau, in: snapshotView(AnalyticsSnapshot(sessions: sessions))))
        #expect(found.subjectId == "bench" && found.tone == .warning)
        #expect(found.values["weight"] == 100 && found.values["sessions"] == 3 && found.values["days"] == 14)
        #expect(found.priority == 74, "60 plus the days since the last increase")
    }

    @Test("twelve days at one weight, or only two sessions, is not a plateau")
    func plateauNearMisses() {
        let tooSoon = [bench("a", daysAgo: 12, kg: 100), bench("b", daysAgo: 6, kg: 100), bench("c", daysAgo: 0, kg: 100)]
        #expect(insight(.plateau, in: snapshotView(AnalyticsSnapshot(sessions: tooSoon))) == nil)
        let two = [bench("a", daysAgo: 14, kg: 100), bench("c", daysAgo: 0, kg: 100)]
        #expect(insight(.plateau, in: snapshotView(AnalyticsSnapshot(sessions: two))) == nil)
    }

    @Test("beating every earlier estimated one-rep max is a personal best")
    func personalBestFires() throws {
        let sessions = [bench("a", daysAgo: 14, kg: 80), bench("b", daysAgo: 7, kg: 85), bench("c", daysAgo: 0, kg: 90)]
        let found = try #require(insight(.personalBest, in: snapshotView(AnalyticsSnapshot(sessions: sessions))))
        #expect(found.subjectId == "bench" && found.tone == .positive && found.priority == 90)
        #expect(found.values["e1rm"] == estimatedOneRepMax(90, reps: 5))
    }

    @Test("a lighter latest session is not a personal best")
    func personalBestNearMiss() {
        let sessions = [bench("a", daysAgo: 14, kg: 90), bench("b", daysAgo: 7, kg: 80), bench("c", daysAgo: 0, kg: 85)]
        #expect(insight(.personalBest, in: snapshotView(AnalyticsSnapshot(sessions: sessions))) == nil)
    }

    @Test("only the three highest-priority insights are returned, best first")
    func insightsAreCappedAndOrdered() {
        // Fires: personal best (90), protein shortfall (70), volume drop (65), calorie drift (50).
        let earlier = (1...13).map { session("s\($0)", daysAgo: $0, sets: [TrainingSet(exerciseId: "bench", reps: 10, weightKg: 50)]) }
        let latest = session("top", daysAgo: 0, sets: [TrainingSet(exerciseId: "bench", reps: 3, weightKg: 100)])
        let days = (0..<7).map { nutrition($0, kcal: 1500, protein: 100) }
        let view = snapshotView(
            AnalyticsSnapshot(nutrition: days, sessions: earlier + [latest]),
            targets: GoalTargets(calorieGoal: 2000, proteinGoal: 150))
        let result = generateInsights(view)
        #expect(maxInsights == 3)
        #expect(result.map(\.kind) == [.personalBest, .proteinShortfall, .volumeDrop])
        #expect(result.map(\.priority) == [90, 70, 65])
    }

    // MARK: - I-4: a win leads, low eating is never praised

    private func stub(_ kind: InsightKind, _ tone: InsightTone, _ priority: Int) -> Insight {
        Insight(kind: kind, tone: tone, priority: priority)
    }

    @Test("a positive insight leads even when warnings outrank it")
    func positiveLeads() {
        let found = [
            stub(.plateau, .warning, 100), stub(.proteinShortfall, .warning, 70),
            stub(.volumeDrop, .warning, 65), stub(.consistencyWin, .positive, 20),
        ]
        #expect(rankInsights(found).map(\.kind) == [.consistencyWin, .plateau, .proteinShortfall])
    }

    @Test("with no positive insight the order is plain priority")
    func noPositiveKeepsPriority() {
        let found = [stub(.calorieDrift, .neutral, 50), stub(.plateau, .warning, 74), stub(.sleepDebt, .warning, 55),
                     stub(.neglectedMuscle, .neutral, 40)]
        #expect(rankInsights(found).map(\.kind) == [.plateau, .sleepDebt, .calorieDrift])
    }

    @Test("the best positive leads; a second positive keeps its priority place")
    func twoPositives() {
        let found = [stub(.plateau, .warning, 100), stub(.consistencyWin, .positive, 85),
                     stub(.personalBest, .positive, 90), stub(.calorieDrift, .neutral, 50)]
        #expect(rankInsights(found).map(\.kind) == [.personalBest, .plateau, .consistencyWin])
    }

    @Test("ranking handles fewer insights than the limit, and an empty list")
    func rankSmallLists() {
        #expect(rankInsights([]).isEmpty)
        #expect(rankInsights([stub(.sleepDebt, .warning, 55), stub(.consistencyWin, .positive, 85)]).map(\.kind)
                == [.consistencyWin, .sleepDebt])
    }

    @Test("a streak leads a long plateau in the real rules")
    func streakLeadsPlateauEndToEnd() throws {
        let sessions = (0..<4).map { bench("p\($0)", daysAgo: 30 - $0 * 10, kg: 100) }   // 30 days flat: priority 90
        let days = (0..<7).map { nutrition($0, protein: 150) }
        let view = snapshotView(AnalyticsSnapshot(nutrition: days, sessions: sessions),
                                targets: GoalTargets(proteinGoal: 150), days: 35)
        let result = generateInsights(view)
        #expect(result.first?.kind == .consistencyWin)
        #expect(result.contains { $0.kind == .plateau })
    }

    @Test("eating well under the target is never a positive insight", arguments: [400.0, 900.0, 1500.0, 1700.0])
    func lowEatingIsNeverPraised(kcal: Double) {
        let days = (0..<7).map { nutrition($0, kcal: kcal, protein: 150) }
        for goal in ["fat_loss", "maintenance", "muscle_gain"] {
            let view = snapshotView(AnalyticsSnapshot(nutrition: days),
                                    targets: GoalTargets(calorieGoal: 2000, proteinGoal: 150, profileGoal: goal))
            let found = generateInsights(view)
            #expect(!found.contains { $0.tone == .positive }, "goal \(goal), \(kcal) kcal")
            #expect(found.first { $0.kind == .calorieDrift }?.values["direction"] == -1)
        }
    }
}
