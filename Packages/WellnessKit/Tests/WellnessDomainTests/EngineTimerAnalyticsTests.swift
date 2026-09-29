import Testing
import Foundation
@testable import WellnessDomain
import WellnessModels

// Fixed clock for everything below: Sunday 2026-09-27 08:00 UTC.
private let now = Date(timeIntervalSince1970: 1_790_496_000)

private var utc: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}

/// `DateHelpers` works in the device time zone, so analytics fixtures do too.
private var local: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = .current
    return c
}

// MARK: - SetupEngine: activity levels (DOM-5)

@Test func legacyActivityKeysMapToTheirTiers() {
    #expect(SetupEngine.activityFactor("lightly_active") == SetupEngine.activityFactor("light"))
    #expect(SetupEngine.activityFactor("moderately_active") == SetupEngine.activityFactor("moderate"))
    #expect(SetupEngine.activityFactor("extra_active") > SetupEngine.activityFactor("very_active"))
    #expect(SetupEngine.activityFactor("moderately_active") == 1.55)
    #expect(SetupEngine.activityFactor("unknown") == 1.2)
    #expect(ActivityLevel(legacy: "moderately_active") == .moderate)
    #expect(ActivityLevel(legacy: "nope") == nil)
}

@Test func legacyKeyNoLongerUnderestimatesTdee() {
    let legacy = SetupEngine.calculateTDEE(1700, activityLevel: "moderately_active")
    let current = SetupEngine.calculateTDEE(1700, activityLevel: "moderate")
    #expect(legacy == current)
}

// MARK: - SetupEngine: product safety (PROD-1…4)

@Test func minorsGetNoFatLossDeficit() {
    let maintenance = SetupEngine.calculateCalorieTarget(tdee: 2500, goal: "maintenance", sex: "male")
    let minor = SetupEngine.calculateCalorieTarget(tdee: 2500, goal: "fat_loss", sex: "male", ageYears: 16)
    let adult = SetupEngine.calculateCalorieTarget(tdee: 2500, goal: "fat_loss", sex: "male", ageYears: 18)
    #expect(minor == maintenance)
    #expect(adult < maintenance)
    // Default (no age) keeps the old behaviour for existing callers.
    #expect(SetupEngine.calculateCalorieTarget(tdee: 2500, goal: "fat_loss", sex: "male") == adult)
}

@Test func underweightUsersGetNoDeficit() {
    let bmi = SetupEngine.bmi(weightKg: 50, heightCm: 180)!
    #expect(bmi < 18.5)
    let t = SetupEngine.calculateCalorieTarget(tdee: 2200, goal: "fat_loss", sex: "female", ageYears: 30, bmi: bmi)
    #expect(t == 2200)
}

@Test func fatLossAllowedHelper() {
    #expect(SetupEngine.isFatLossAllowed(ageYears: 30, weightKg: 80, heightCm: 178))
    #expect(!SetupEngine.isFatLossAllowed(ageYears: 17, weightKg: 80, heightCm: 178))
    #expect(SetupEngine.isFatLossAllowed(ageYears: 18, weightKg: 80, heightCm: 178))
    #expect(!SetupEngine.isFatLossAllowed(ageYears: 30, weightKg: 55, heightCm: 180)) // BMI 17.0
    #expect(SetupEngine.isFatLossAllowed(ageYears: 30, weightKg: 60, heightCm: 180))  // BMI 18.5 boundary
    #expect(SetupEngine.isFatLossAllowed(ageYears: 30, weightKg: 80, heightCm: 0))    // unknown height doesn't block
}

@Test func calculateTargetsAppliesTheGuards() {
    let minor = SetupEngine.calculateTargets(
        sex: "male", weightKg: 60, heightCm: 170, ageYears: 15, goal: "fat_loss", activityLevel: "moderate"
    )
    #expect(minor.calorieTarget == (minor.tdee / 10).rounded() * 10)
    let adult = SetupEngine.calculateTargets(
        sex: "male", weightKg: 60, heightCm: 170, ageYears: 25, goal: "fat_loss", activityLevel: "moderate"
    )
    #expect(adult.calorieTarget < minor.calorieTarget)
}

@Test func otherSexUsesTheMidpointConstant() {
    let male = SetupEngine.calculateBMR(sex: "male", weightKg: 70, heightCm: 170, ageYears: 30)
    let female = SetupEngine.calculateBMR(sex: "female", weightKg: 70, heightCm: 170, ageYears: 30)
    let other = SetupEngine.calculateBMR(sex: "other", weightKg: 70, heightCm: 170, ageYears: 30)
    #expect(abs(other - (male + female) / 2) < 0.001)
    #expect(SetupEngine.sexConstant("male") == 5)
    #expect(SetupEngine.sexConstant("female") == -161)
    #expect(SetupEngine.sexConstant("prefer_not_to_say") == -78)
}

@Test func macroCaloriesNeverExceedTheTargetForExtremeProfiles() {
    let profiles: [(String, Double, Int, Int, String, String)] = [
        ("female", 150, 160, 60, "fat_loss", "sedentary"),   // heavy, low target
        ("female", 40, 150, 70, "fat_loss", "sedentary"),
        ("male", 200, 170, 50, "maintenance", "sedentary"),
        ("female", 120, 155, 45, "fat_loss", "light"),
        ("other", 90, 165, 35, "muscle_gain", "very_active"),
        ("male", 55, 190, 20, "muscle_gain", "extra_active"),
        ("female", 130, 150, 80, "mobility_rehab", "sedentary"),
    ]
    for (sex, w, h, age, goal, act) in profiles {
        let t = SetupEngine.calculateTargets(
            sex: sex, weightKg: w, heightCm: h, ageYears: age, goal: goal, activityLevel: act
        )
        let macroKcal = t.proteinG * 4 + t.fatG * 9 + t.carbsG * 4
        // Rounding of the three macros can add at most ~ (0.5*4 + 0.5*9 + 0.5*4) kcal.
        #expect(macroKcal <= t.calorieTarget + 9, "\(sex) \(w)kg \(goal): macros \(macroKcal) > target \(t.calorieTarget)")
        #expect(t.proteinG >= 0 && t.fatG >= 0 && t.carbsG >= 0)
    }
}

@Test func fatFloorUsesReferenceWeightNotBodyWeight() {
    let heavy = SetupEngine.minimumFatGrams(weightKg: 150, heightCm: 165)
    #expect(heavy < 150 * 0.6)
    #expect(SetupEngine.minimumFatGrams(weightKg: 70, heightCm: 180) == 70 * 0.6)
    #expect(SetupEngine.minimumFatGrams(weightKg: 70) == 70 * 0.6) // no height: body weight
}

// MARK: - Legacy vocabularies (ARC-6 / ALN-6)

@Test func muscleGroupResolvesEnglishHebrewAndKeys() {
    #expect(MuscleGroup(legacy: "Chest") == .chest)
    #expect(MuscleGroup(legacy: "chest") == .chest)
    #expect(MuscleGroup(legacy: "חזה") == .chest)
    #expect(MuscleGroup(legacy: "abs") == .core)
    #expect(MuscleGroup(legacy: "ליבה") == .core)
    #expect(MuscleGroup(legacy: " Quadriceps ") == .quadriceps)
    #expect(MuscleGroup(legacy: "ארבע-ראשי") == .quadriceps)
    #expect(MuscleGroup(legacy: "nonsense") == nil)
    #expect(MuscleGroup.quadriceps.labelKey == "muscleQuadriceps")
    #expect(MuscleGroup.core.labelKey == "muscleCore")
}

@Test func exerciseUnitFoldsLegacySpellings() {
    #expect(ExerciseUnit(legacy: "kg") == .kg)
    #expect(ExerciseUnit(legacy: "lbs") == .kg)
    #expect(ExerciseUnit(legacy: "bw") == .bodyweight)
    #expect(ExerciseUnit(legacy: "bodyweight") == .bodyweight)
    #expect(ExerciseUnit(legacy: "band") == .band)
    #expect(ExerciseUnit(legacy: "min") == .minutes)
    #expect(ExerciseUnit(legacy: "furlongs") == nil)
    #expect(ExerciseUnit.kg.isLoaded && !ExerciseUnit.band.isLoaded)
}

// MARK: - RestTimer (WO-3)

@Test func restTimerCountsDownFromAnEndDate() {
    let t = RestTimer(startingAt: now, seconds: 90)
    #expect(t.remainingSeconds(at: now) == 90)
    #expect(t.remainingSeconds(at: now.addingTimeInterval(30)) == 60)
    #expect(t.remainingSeconds(at: now.addingTimeInterval(30.4)) == 60) // rounds up
    #expect(!t.isFinished(at: now.addingTimeInterval(89)))
    #expect(t.isFinished(at: now.addingTimeInterval(90)))
    #expect(t.remainingSeconds(at: now.addingTimeInterval(500)) == 0)
}

@Test func restTimerSurvivesBeingAwayForAWhile() {
    // The old tick counter froze on tab switches/backgrounding; an end date can't.
    let t = RestTimer(startingAt: now, seconds: 120)
    let later = now.addingTimeInterval(45 * 60)
    #expect(t.isFinished(at: later))
    let mid = RestTimer(startingAt: now, seconds: 120)
    #expect(mid.remainingSeconds(at: now.addingTimeInterval(100)) == 20)
}

@Test func restTimerAdjustKeepsElapsedAndNeverGoesNegative() {
    var t = RestTimer(startingAt: now, seconds: 60)
    let at = now.addingTimeInterval(20)
    t.adjust(by: 15, at: at)
    #expect(t.remainingSeconds(at: at) == 55)
    #expect(t.totalSeconds == 75)
    #expect(abs(t.progress(at: at) - 20.0 / 75.0) < 0.001)
    t.adjust(by: -15, at: at)
    #expect(t.remainingSeconds(at: at) == 40)
    t.adjust(by: -600, at: at)
    #expect(t.remainingSeconds(at: at) == 0)
    #expect(t.isFinished(at: at))
}

@Test func restTimerProgressIsBounded() {
    let t = RestTimer(startingAt: now, seconds: 60)
    #expect(t.progress(at: now) == 0)
    #expect(t.progress(at: now.addingTimeInterval(1000)) == 1)
    #expect(RestTimer(startingAt: now, seconds: 0).progress(at: now) == 1)
}

// MARK: - WorkoutHistory summaries (GAP-5 / GAP-6)

private func session(_ id: String, at start: Date, minutes: Double?, sets: [(String, Int, Double?)]) -> WorkoutSession {
    WorkoutSession(
        id: id, startedAt: start,
        endedAt: minutes.map { start.addingTimeInterval($0 * 60) },
        sets: sets.enumerated().map { i, s in
            SetEntry(id: "\(id)-\(i)", sessionId: id, exerciseId: s.0, orderIndex: i, reps: s.1, weight: s.2)
        }
    )
}

@Test func weekIntervalIsSundayFirstRegardlessOfLocale() {
    var mondayFirst = utc
    mondayFirst.firstWeekday = 2
    // now is a Sunday: the week starts today, not six days ago.
    let w = WorkoutHistory.weekInterval(containing: now, calendar: mondayFirst)
    #expect(w.start == utc.startOfDay(for: now))
    #expect(w.end == utc.date(byAdding: .day, value: 7, to: w.start))
    let wed = utc.date(byAdding: .day, value: 3, to: now)!
    #expect(WorkoutHistory.weekInterval(containing: wed, calendar: mondayFirst).start == w.start)
    let sat = utc.date(byAdding: .day, value: 6, to: now)!
    #expect(WorkoutHistory.weekInterval(containing: sat, calendar: mondayFirst).start == w.start)
    let nextSun = utc.date(byAdding: .day, value: 7, to: now)!
    #expect(WorkoutHistory.weekInterval(containing: nextSun, calendar: mondayFirst).start == w.end)
}

@Test func summaryCountsSessionsSetsVolumeAndTimeHalfOpen() {
    let day = WorkoutHistory.dayInterval(containing: now, calendar: utc)
    let inside = session("a", at: now, minutes: 45, sets: [("1", 10, 50), ("1", 8, 55), ("2", 12, nil)])
    let atEnd = session("b", at: day.end, minutes: 30, sets: [("1", 5, 100)])
    let before = session("c", at: day.start.addingTimeInterval(-1), minutes: 30, sets: [("1", 5, 100)])
    let s = WorkoutHistory.summarize([inside, atEnd, before], in: day)
    #expect(s.sessionCount == 1)
    #expect(s.totalSets == 3)
    #expect(s.totalVolumeKg == 10 * 50 + 8 * 55)
    #expect(s.totalSeconds == 45 * 60)
    #expect(WorkoutHistory.summarize([], in: day) == .empty)
}

@Test func unfinishedSessionsAreExcludedFromProgress() {
    let done = session("a", at: now, minutes: 40, sets: [("1", 5, 100)])
    let open = session("b", at: now, minutes: nil, sets: [("1", 5, 200)])
    let summaries = WorkoutHistory.exerciseSummaries(from: [done, open])
    #expect(summaries.count == 1)
    #expect(summaries[0].bestSetWeightKg == 100)
}

// MARK: - StrengthProgress (latent analytics)

@Test func e1rmComesFromTheBestSetNotTheHeaviest() {
    let day = local.startOfDay(for: now)
    let s = TrainingSession(id: "s", startedAt: day, duration: 3600, sets: [
        TrainingSet(exerciseId: "sq", reps: 1, weightKg: 100),
        TrainingSet(exerciseId: "sq", reps: 10, weightKg: 90),
    ])
    let p = buildExerciseProgress([s])["sq"]!
    let point = p.sessions[0]
    #expect(point.e1rm == estimatedOneRepMax(90, reps: 10)) // 120 > 100
    #expect(point.topWeightKg == 90)
    #expect(point.repsAtTopWeight == 10)
}

@Test func zeroRepSetsNeverCountAsTheTopSetOrAPersonalBest() {
    let d1 = local.startOfDay(for: now)
    let d2 = local.date(byAdding: .day, value: 7, to: d1)!
    let d3 = local.date(byAdding: .day, value: 14, to: d1)!
    let sessions = [
        TrainingSession(id: "1", startedAt: d1, duration: 60, sets: [TrainingSet(exerciseId: "b", reps: 5, weightKg: 80)]),
        TrainingSession(id: "2", startedAt: d2, duration: 60, sets: [TrainingSet(exerciseId: "b", reps: 5, weightKg: 82.5)]),
        TrainingSession(id: "3", startedAt: d3, duration: 60, sets: [
            TrainingSet(exerciseId: "b", reps: 0, weightKg: 300),
            TrainingSet(exerciseId: "b", reps: 4, weightKg: 70),
        ]),
    ]
    let progress = buildExerciseProgress(sessions)
    #expect(progress["b"]!.sessions.last!.topWeightKg == 70)
    let plateau = detectPlateaus(progress).first { $0.exerciseId == "b" }!
    #expect(!plateau.isPersonalBest)
}

@Test func plateauOrderIsDeterministicForTies() {
    let d = local.startOfDay(for: now)
    var sessions: [TrainingSession] = []
    for id in ["z", "a", "m"] {
        for i in 0..<3 {
            sessions.append(TrainingSession(
                id: "\(id)\(i)", startedAt: local.date(byAdding: .day, value: i * 7, to: d)!, duration: 60,
                sets: [TrainingSet(exerciseId: id, reps: 5, weightKg: 100)]
            ))
        }
    }
    for _ in 0..<20 {
        let order = detectPlateaus(buildExerciseProgress(sessions)).map(\.exerciseId)
        #expect(order == ["a", "m", "z"])
    }
}

// MARK: - MetricSeries (latent analytics)

@Test func metricSeriesToleratesNonPositiveWindows() {
    let pts = (0..<5).map { TimeSeriesPoint(t: now.addingTimeInterval(Double($0) * 86400), value: Double($0)) }
    let s = MetricSeries(pts)
    #expect(s.movingAverage(0).points.count == 5)
    #expect(s.movingAverage(-3).points.count == 5)
    #expect(s.tailAverage(0) == nil)
    #expect(s.tailAverage(-1) == nil)
    #expect(s.tailAverage(2) == 3.5)
    #expect(s.tailAverage(50) == 2)
}

// MARK: - Goal scoring / insights (latent analytics)

@Test func nonSleepTrackersCanHaveAPerfectDay() {
    let targets = GoalTargets(calorieGoal: 2000, proteinGoal: 100, trainingDaysPerWeek: 3, tracksSleep: false)
    #expect(!targets.applicable.contains(.sleep))
    let day = local.startOfDay(for: now)
    let range = DateRange(day, local.date(byAdding: .day, value: 1, to: day)!)
    let nutrition = [DailyNutrition(dateInt: DateHelpers.dateToInt(day), kcal: 2000, protein: 110, carbs: 200, fat: 60, logged: true)]
    let session = TrainingSession(id: "t", startedAt: day, duration: 3600, sets: [])
    let days = GoalScoring.scoreGoalDays(range: range, targets: targets, nutrition: nutrition, sessions: [session], sleep: [])
    #expect(days.count == 1)
    #expect(days[0].isPerfect)
    #expect(!days[0].met.contains(.sleep))
}

@Test func sleepTrackersStillScoreSleep() {
    let targets = GoalTargets(sleepGoalHours: 8, tracksSleep: true)
    #expect(targets.applicable == [.sleep])
    let day = local.startOfDay(for: now)
    let range = DateRange(day, local.date(byAdding: .day, value: 1, to: day)!)
    let night = SleepNight(day: day, hours: 8, startedAt: day.addingTimeInterval(-3600))
    let days = GoalScoring.scoreGoalDays(range: range, targets: targets, nutrition: [], sessions: [], sleep: [night])
    #expect(days[0].isPerfect)
}

private func snapshotView(
    _ snapshot: AnalyticsSnapshot, targets: GoalTargets = GoalTargets(), days: Int = 14, bucket: AnalyticsBucket = .day
) -> AnalyticsView {
    let end = local.date(byAdding: .day, value: 1, to: local.startOfDay(for: now))!
    let start = local.date(byAdding: .day, value: -days, to: end)!
    return AnalyticsView.compute(range: DateRange(start, end), bucket: bucket, targets: targets, snapshot: snapshot)
}

@Test func sleepDebtDoesNotFireForPeopleWhoDontTrackSleep() {
    let view = snapshotView(AnalyticsSnapshot(), targets: GoalTargets(trainingDaysPerWeek: 3, tracksSleep: false))
    #expect(!generateInsights(view).contains { $0.kind == .sleepDebt })
}

@Test func sleepQualityIsKeyedByStartOfDay() {
    let day = local.startOfDay(for: now)
    // Timestamped mid-afternoon rather than at midnight.
    let night = SleepNight(day: day.addingTimeInterval(15 * 3600), hours: 7, startedAt: day, quality: 4)
    let view = snapshotView(AnalyticsSnapshot(sleep: [night]))
    #expect(view.sleepQuality.latest == 4)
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
