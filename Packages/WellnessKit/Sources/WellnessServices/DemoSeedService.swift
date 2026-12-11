#if DEBUG
import Foundation
import WellnessModels
import WellnessCatalog
import WellnessDomain
import WellnessPersistence

public struct DemoSeedService: Sendable {
    private let food: any FoodStore
    private let meal: any MealStore
    private let mealTemplate: any MealTemplateStore
    private let exercise: any ExerciseStore
    private let workoutTemplate: any WorkoutTemplateStore
    private let workoutSession: any WorkoutSessionStore
    private let sleep: any SleepStore
    private let bodyWeight: any BodyWeightStore
    private let event: any ScheduledEventStore
    private let profile: any UserProfileStore
    private let prefs: Preferences

    public static let historyDays = 183

    public init(
        food: any FoodStore,
        meal: any MealStore,
        mealTemplate: any MealTemplateStore,
        exercise: any ExerciseStore,
        workoutTemplate: any WorkoutTemplateStore,
        workoutSession: any WorkoutSessionStore,
        sleep: any SleepStore,
        bodyWeight: any BodyWeightStore,
        event: any ScheduledEventStore,
        profile: any UserProfileStore,
        prefs: Preferences
    ) {
        self.food = food; self.meal = meal; self.mealTemplate = mealTemplate
        self.exercise = exercise; self.workoutTemplate = workoutTemplate
        self.workoutSession = workoutSession; self.sleep = sleep
        self.bodyWeight = bodyWeight; self.event = event
        self.profile = profile; self.prefs = prefs
    }

    public func seed(
        language: AppLanguage = .hebrew,
        includeHistoryEvents: Bool = true,
        now: Date = .now,
        historyDays: Int = DemoSeedService.historyDays
    ) async throws {
        prefs.contentLanguage = language

        let p = seedProfile()
        try await profile.saveProfile(p)

        try await seedCatalog(language)
        try await generatePlan(p, language: language, now: now)
        try await applyEdits(language)
        try await seedHistory(
            p, language: language, includeHistoryEvents: includeHistoryEvents, now: now, historyDays: historyDays
        )
        try await verifyBackupRoundTrip()
    }

    // MARK: - Profile

    private func seedProfile() -> UserProfile {
        SetupEngine.createUserProfile(
            sex: "male", ageYears: 31, heightCm: 180, weightKg: 82.5,
            goal: "muscle_gain", activityLevel: "moderate",
            trainingDaysPerWeek: 4, trainingExperience: "intermediate",
            equipment: ["dumbbells", "barbell_rack", "pullup_bar", "bands"],
            dietType: "omnivore", mealCountPerDay: "4",
            exclusions: ["shellfish"], injuries: ["shoulder"],
            energyUnit: "kcal", weightUnit: "g"
        )
    }

    // MARK: - Catalog

    private func seedCatalog(_ language: AppLanguage) async throws {
        for starter in Catalog.foods {
            try await food.insertFood(starter.toFoodItem(language: language))
        }
        for starter in Catalog.exercises {
            try await exercise.insertExercise(starter.toExercise(language: language))
        }
    }

    // MARK: - Plan

    private func generatePlan(_ p: UserProfile, language: AppLanguage, now: Date) async throws {
        let allFoods = try await food.allFoods()
        let allExercises = try await exercise.allExercises()

        let catalogNameById = Dictionary(
            uniqueKeysWithValues: Catalog.foods.map { ($0.id, $0.name) }
        )

        let workoutGen = WorkoutTemplateGenerator(profile: p, language: language)
        let workoutResults = workoutGen.generateTemplates(
            allExercises: allExercises, makeId: { UUID().uuidString }
        )
        for (template, exercises) in workoutResults {
            var t = template
            t.exercises = exercises
            try await workoutTemplate.insertWorkoutTemplate(t)
            for ex in exercises {
                try await workoutTemplate.insertTemplateExercise(ex)
            }
        }

        let mealGen = MealTemplateGenerator(profile: p, language: language)
        let mealResults = mealGen.generateTemplates(
            availableFoods: allFoods, catalogNameById: catalogNameById,
            makeId: { UUID().uuidString }
        )
        for result in mealResults {
            var t = result.template
            t.items = result.items
            try await mealTemplate.insertMealTemplate(t)
            for item in result.items {
                try await mealTemplate.insertMealTemplateItem(item)
            }
        }

        let wRefs = workoutResults.map {
            CalendarScheduleGenerator.WorkoutTemplateRef(
                id: $0.0.id, name: $0.0.name, origin: $0.0.origin, kind: $0.0.kind
            )
        }
        let mRefs = mealResults.map {
            CalendarScheduleGenerator.MealTemplateRef(
                id: $0.template.id, name: $0.template.name, origin: $0.template.origin,
                slot: $0.template.slot
            )
        }
        let existing = try await event.allScheduledEvents()
        if existing.isEmpty {
            let calGen = CalendarScheduleGenerator(profile: p, language: language)
            let events = calGen.buildSchedule(
                workoutTemplates: wRefs, mealTemplates: mRefs, now: now,
                makeId: { UUID().uuidString }
            )
            for ev in events {
                try await event.insertScheduledEvent(ev)
            }
        }
    }

    // MARK: - Edits

    private func applyEdits(_ language: AppLanguage) async throws {
        let templates = try await workoutTemplate.allWorkoutTemplates()
        guard let first = templates.first else { return }

        var updated = first
        updated.customRest = true
        try await workoutTemplate.updateWorkoutTemplate(updated)

        let rows = try await workoutTemplate.templateExercises(byTemplateId: first.id)
        if rows.count >= 3 {
            for row in rows {
                try await workoutTemplate.deleteTemplateExercise(id: row.id)
            }
            var rebuilt: [TemplateExercise] = []
            for (i, row) in rows.enumerated() {
                rebuilt.append(reindex(row, index: rebuilt.count))
                if i == 0 || i == rows.count / 2 {
                    rebuilt.append(TemplateExercise(
                        id: UUID().uuidString, templateId: first.id,
                        exerciseId: "", orderIndex: rebuilt.count,
                        defaultSets: 0, defaultRestSeconds: i == 0 ? 90 : 210,
                        isRest: true
                    ))
                }
            }
            for row in rebuilt {
                try await workoutTemplate.insertTemplateExercise(row)
            }
        }

        if templates.count > 1 {
            let second = templates[1]
            let sRows = try await workoutTemplate.templateExercises(byTemplateId: second.id)
            if let first = sRows.first {
                var u = first
                u.defaultSets = 5; u.defaultReps = 5; u.defaultWeight = 92.5
                u.defaultRestSeconds = 225
                try await workoutTemplate.updateTemplateExercise(u)
            }
            if sRows.count > 1 {
                var u = sRows[1]
                u.defaultSets = 3; u.defaultReps = 15
                u.defaultWeight = nil; u.defaultRestSeconds = nil
                try await workoutTemplate.updateTemplateExercise(u)
            }
        }

        try await food.insertFood(FoodItem(
            id: "demo-user-food",
            name: language == .hebrew ? "לזניה של סבתא" : "Nonna's Lasagne",
            brand: language == .hebrew ? "בית" : "Home",
            unit: "100g", kcalPerUnit: 182, proteinPerUnit: 11.4,
            carbsPerUnit: 14.2, fatPerUnit: 8.9
        ))
        try await exercise.insertExercise(Exercise(
            id: "demo-user-exercise",
            name: language == .hebrew ? "נשיאת שק חול" : "Sandbag Carry",
            primaryMuscle: language == .hebrew ? "כל הגוף" : "Full Body",
            unit: "kg"
        ))
    }

    private func reindex(_ row: TemplateExercise, index: Int) -> TemplateExercise {
        var r = row; r.orderIndex = index; return r
    }

    // MARK: - History

    private func seedHistory(
        _ p: UserProfile, language: AppLanguage, includeHistoryEvents: Bool, now: Date, historyDays: Int
    ) async throws {
        let templates = try await workoutTemplate.allWorkoutTemplates()
        let mealTemplates = try await mealTemplate.allMealTemplates()
        let today = now
        let cal = Calendar.wellnessGregorian
        var rng = SeededRNG(seed: 20260809)

        for daysAgo in stride(from: historyDays, through: 0, by: -1) {
            let day = cal.date(byAdding: .day, value: -daysAgo, to: cal.startOfDay(for: today))!
            let progress = 1.0 - Double(daysAgo) / Double(historyDays)
            let isToday = daysAgo == 0
            let skipped = !isToday && rng.nextInt(bound: 14) == 0

            var seededMeals = false
            var seededWorkout = false

            if !skipped && !mealTemplates.isEmpty {
                try await seedDayMeals(day, mealTemplates, p, alwaysOnTarget: isToday, now: now, rng: &rng)
                seededMeals = true
            }
            if !skipped && !templates.isEmpty && (isToday || trainsOn(day)) {
                seededWorkout = try await seedSession(day, templates, progress, now: now, rng: &rng)
            }
            if !skipped {
                try await seedNight(day, guaranteedGood: isToday, now: now, rng: &rng)
            }
            if cal.component(.weekday, from: day) == 2, // Monday
               let weighedAt = cal.date(bySettingHour: 7, minute: 30, second: 0, of: day), weighedAt <= now {
                let bw = BodyWeightEntry(
                    id: UUID().uuidString,
                    recordedAt: weighedAt,
                    kg: p.weightKg - 4.5 + progress * 4.5 + (rng.nextDouble() - 0.5) * 0.6
                )
                try await bodyWeight.insertBodyWeightEntry(bw)
            }

            if includeHistoryEvents && !isToday && !skipped && daysAgo <= 7 {
                try await seedDayEvents(
                    day, mealTemplates: mealTemplates, workoutTemplates: templates,
                    seededMeals: seededMeals, seededWorkout: seededWorkout, language: language, rng: &rng
                )
            }
        }
    }

    private func seedDayEvents(
        _ day: Date, mealTemplates: [MealTemplate], workoutTemplates: [WorkoutTemplate],
        seededMeals: Bool, seededWorkout: Bool, language: AppLanguage, rng: inout SeededRNG
    ) async throws {
        let cal = Calendar.wellnessGregorian

        if seededMeals {
            let mealHours = [8, 13, 19]
            for i in 0..<3 {
                let template = mealTemplates[rng.nextInt(bound: mealTemplates.count)]
                let at = cal.date(bySettingHour: mealHours[i], minute: rng.nextInt(bound: 30), second: 0, of: day)!
                let missed = rng.nextInt(bound: 8) == 0
                try await event.insertScheduledEvent(ScheduledEvent(
                    id: UUID().uuidString,
                    title: template.name,
                    type: .meal,
                    scheduledAt: at,
                    completedAt: missed ? nil : at.addingTimeInterval(Double(rng.nextInt(bound: 30)) * 60),
                    status: missed ? .missed : .completed,
                    templateId: template.id
                ))
            }
        }

        if seededWorkout {
            let ref = cal.dateComponents([.day], from: Date(timeIntervalSinceReferenceDate: 0), to: day).day ?? 0
            let template = workoutTemplates[ref % workoutTemplates.count]
            let startAt = cal.date(bySettingHour: 18, minute: rng.nextInt(bound: 40), second: 0, of: day)!
            try await event.insertScheduledEvent(ScheduledEvent(
                id: UUID().uuidString,
                title: template.name,
                type: .workout,
                scheduledAt: startAt,
                completedAt: startAt.addingTimeInterval(Double(45 + rng.nextInt(bound: 30)) * 60),
                status: .completed,
                templateId: template.id
            ))
        }

        let bedAt = cal.date(bySettingHour: 22, minute: rng.nextInt(bound: 60), second: 0, of: day)!
        try await event.insertScheduledEvent(ScheduledEvent(
            id: UUID().uuidString,
            title: language == .hebrew ? "שינה" : "Sleep",
            type: .sleep,
            scheduledAt: bedAt,
            completedAt: bedAt.addingTimeInterval(Double(6 + rng.nextInt(bound: 3)) * 3600),
            status: .completed
        ))
    }

    private func trainsOn(_ day: Date) -> Bool {
        let wd = Calendar.wellnessGregorian.component(.weekday, from: day)
        return [2, 3, 5, 6].contains(wd) // Mon, Tue, Thu, Fri
    }

    private func seedDayMeals(
        _ day: Date, _ templates: [MealTemplate], _ p: UserProfile,
        alwaysOnTarget: Bool, now: Date, rng: inout SeededRNG
    ) async throws {
        let cal = Calendar.wellnessGregorian
        let dateInt = cal.component(.year, from: day) * 10000
            + cal.component(.month, from: day) * 100
            + cal.component(.day, from: day)

        let missed = !alwaysOnTarget && rng.nextInt(bound: 5) == 0
        let factor = missed
            ? 0.78 + rng.nextDouble() * 0.15
            : 0.98 + rng.nextDouble() * 0.14
        let targetKcal = Double(p.calorieTarget) * factor

        struct PlannedItem {
            let mealName: String; let at: Date; let food: FoodItem; let amount: Double
        }
        var planned: [PlannedItem] = []
        let mealCount = 3 + rng.nextInt(bound: 2)
        for i in 0..<mealCount {
            let template = templates[rng.nextInt(bound: templates.count)]
            let at = cal.date(bySettingHour: 8 + i * 4, minute: rng.nextInt(bound: 60), second: 0, of: day)!
            for item in template.items {
                if let f = try await food.food(byId: item.foodId) {
                    planned.append(PlannedItem(
                        mealName: template.name, at: at, food: f,
                        amount: item.amount * (0.9 + rng.nextDouble() * 0.2)
                    ))
                }
            }
        }
        // Today's later meals haven't happened yet (TS-4). Drawn first, dropped
        // after, so the random sequence (and every other day) stays the same.
        planned.removeAll { $0.at > now }
        guard !planned.isEmpty else { return }

        let rawKcal = planned.reduce(0.0) { $0 + $1.food.kcalPerUnit * $1.amount }
        let scale = rawKcal <= 0 ? 1.0 : targetKcal / rawKcal

        var byMeal: [Date: String] = [:]
        for p in planned {
            var mealId = byMeal[p.at]
            if mealId == nil {
                mealId = UUID().uuidString
                byMeal[p.at] = mealId
                try await meal.insertMeal(Meal(
                    id: mealId!, date: dateInt, name: p.mealName,
                    createdAt: p.at, updatedAt: p.at, loggedAt: p.at
                ))
            }
            let amount = p.amount * scale
            try await meal.insertMealItem(MealItem(
                id: UUID().uuidString, mealId: mealId!,
                foodId: p.food.id, amount: amount,
                kcal: p.food.kcalPerUnit * amount,
                protein: p.food.proteinPerUnit * amount,
                carbs: p.food.carbsPerUnit * amount,
                fat: p.food.fatPerUnit * amount
            ))
        }
    }

    private func seedSession(
        _ day: Date, _ templates: [WorkoutTemplate],
        _ progress: Double, now: Date, rng: inout SeededRNG
    ) async throws -> Bool {
        let cal = Calendar.wellnessGregorian
        let ref = Calendar.wellnessGregorian.dateComponents([.day], from: Date(timeIntervalSinceReferenceDate: 0), to: day).day ?? 0
        let template = templates[ref % templates.count]
        let rows = try await workoutTemplate.templateExercises(byTemplateId: template.id)
        guard !rows.isEmpty else { return false }

        let startedAt = cal.date(bySettingHour: 18, minute: rng.nextInt(bound: 40), second: 0, of: day)!
        let sessionId = UUID().uuidString
        var sets: [SetEntry] = []
        var order = 0

        for row in rows where !row.isRest {
            guard let _ = try await exercise.exercise(byId: row.exerciseId) else { continue }
            for setIndex in 0..<row.defaultSets {
                let reps = row.defaultReps ?? 10
                let base = row.defaultWeight
                sets.append(SetEntry(
                    id: UUID().uuidString, sessionId: sessionId,
                    exerciseId: row.exerciseId, orderIndex: order,
                    reps: setIndex == row.defaultSets - 1
                        ? max(1, reps - rng.nextInt(bound: 2))
                        : reps,
                    weight: base.map { (($0 * (0.75 + progress * 0.35)) / 2.5).rounded() * 2.5 },
                    restSeconds: resolveRestSeconds(
                        explicitSeconds: row.defaultRestSeconds,
                        reps: row.defaultReps,
                        globalDefaultSeconds: 90
                    )
                ))
                order += 1
            }
        }

        let endedAt = startedAt.addingTimeInterval(Double(45 + rng.nextInt(bound: 30)) * 60)
        // Today's evening workout hasn't happened yet (TS-4).
        guard endedAt <= now else { return false }
        try await workoutSession.insertWorkoutSession(WorkoutSession(
            id: sessionId, templateId: template.id,
            startedAt: startedAt, endedAt: endedAt, sets: sets
        ))
        for s in sets {
            try await workoutSession.insertSetEntry(s)
        }
        return true
    }

    private func seedNight(_ day: Date, guaranteedGood: Bool, now: Date, rng: inout SeededRNG) async throws {
        let cal = Calendar.wellnessGregorian
        let minuteOffset = rng.nextInt(bound: 120)
        let base = cal.date(bySettingHour: 22 + minuteOffset / 60, minute: minuteOffset % 60, second: 0, of: day)!
        let bedtime = cal.date(byAdding: .day, value: -1, to: base)!
        let hours = guaranteedGood
            ? 8.0 + rng.nextDouble() * 0.5
            : 6.0 + rng.nextDouble() * 2.5
        // Seeded before the night ended: it ends now (TS-4).
        let entry = SleepEntry(
            id: UUID().uuidString, startedAt: bedtime,
            endedAt: min(bedtime.addingTimeInterval(hours * 3600), now),
            quality: 2 + rng.nextInt(bound: 4)
        )
        try await sleep.insertSleepEntry(entry)
    }

    // MARK: - Round-trip

    private func verifyBackupRoundTrip() async throws {
        let backup = BackupService(
            food: food, meal: meal, mealTemplate: mealTemplate,
            exercise: exercise, workoutTemplate: workoutTemplate,
            workoutSession: workoutSession, sleep: sleep,
            bodyWeight: bodyWeight, event: event, profile: profile,
            prefs: prefs
        )
        let before = try await backup.rowCounts()
        let json = try await backup.exportToJSON()

        // Import into the same stores (idempotent due to unique constraints)
        try await backup.importFromJSON(json)
        let after = try await backup.rowCounts()

        if before != after {
            print("[DEMO] BACKUP ROUND-TRIP MISMATCH: \(before) vs \(after)")
        }
    }
}

// MARK: - Deterministic RNG

struct SeededRNG: Sendable {
    private var state: UInt64

    init(seed: UInt64) { self.state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    mutating func nextInt(bound: Int) -> Int {
        guard bound > 0 else { return 0 }
        return Int(next() % UInt64(bound))
    }

    mutating func nextDouble() -> Double {
        Double(next() & 0x1F_FFFF_FFFF_FFFF) / Double(1 << 53)
    }
}
#endif
