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
    private let occurrence: (any EventOccurrenceStore)?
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
        occurrence: (any EventOccurrenceStore)? = nil,
        prefs: Preferences
    ) {
        self.food = food; self.meal = meal; self.mealTemplate = mealTemplate
        self.exercise = exercise; self.workoutTemplate = workoutTemplate
        self.workoutSession = workoutSession; self.sleep = sleep
        self.bodyWeight = bodyWeight; self.event = event
        self.profile = profile; self.prefs = prefs; self.occurrence = occurrence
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
        // The plan starts where the history does, so every past day has its plan
        // and the logs below are made from it (CAL-23).
        let cal = Calendar.wellnessGregorian
        let windowStart = cal.date(byAdding: .day, value: -historyDays, to: cal.startOfDay(for: now)) ?? now
        try await generatePlan(p, language: language, now: windowStart)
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
        let workoutTemplates = try await workoutTemplate.allWorkoutTemplates()
        let mealTemplates = try await mealTemplate.allMealTemplates()
        let plan = try await event.allScheduledEvents()
        let today = now
        let cal = Calendar.wellnessGregorian
        var rng = SeededRNG(seed: 20260809)

        for daysAgo in stride(from: historyDays, through: 0, by: -1) {
            let day = cal.date(byAdding: .day, value: -daysAgo, to: cal.startOfDay(for: today))!
            let local = LocalDate(day, calendar: cal)
            let planned = plan.filter { RecurrenceMatcher.occurs($0, on: local, calendar: cal) }
                .sorted { $0.scheduledAt.timeIntervalSince(cal.startOfDay(for: $0.scheduledAt))
                        < $1.scheduledAt.timeIntervalSince(cal.startOfDay(for: $1.scheduledAt)) }
            let progress = 1.0 - Double(daysAgo) / Double(historyDays)
            let isToday = daysAgo == 0
            let skipped = !isToday && rng.nextInt(bound: 14) == 0

            if !skipped && !mealTemplates.isEmpty {
                try await seedDayMeals(day, planned.filter { $0.type == .meal }, mealTemplates, p,
                                       alwaysOnTarget: isToday, link: includeHistoryEvents, now: now, rng: &rng)
            }
            if !skipped && !workoutTemplates.isEmpty {
                for ev in planned where ev.type == .workout {
                    // Most planned workouts happen; some are missed (CAL-21 has something to show).
                    guard isToday || rng.nextInt(bound: 8) != 0 else { continue }
                    let template = workoutTemplates.first { $0.id == ev.templateId } ?? workoutTemplates[0]
                    let id = try await seedSession(day, template, at: ev.scheduledAt, progress,
                                                   source: includeHistoryEvents ? ev.id : nil, now: now, rng: &rng)
                    if let id, includeHistoryEvents { try await link(ev.id, on: local, log: id) }
                }
            }
            if !skipped {
                // The night ending this morning began the evening before: it is that
                // evening's planned bedtime.
                let eve = local.adding(days: -1, calendar: cal)
                let bedtime = plan.first { $0.type == .sleep && RecurrenceMatcher.occurs($0, on: eve, calendar: cal) }
                let id = try await seedNight(day, guaranteedGood: isToday,
                                             source: includeHistoryEvents ? bedtime?.id : nil, now: now, rng: &rng)
                if let bedtime, includeHistoryEvents { try await link(bedtime.id, on: eve, log: id) }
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
        }
    }

    /// The occurrence record the app writes when a log is made from a plan item.
    private func link(_ eventId: String, on day: LocalDate, log: String) async throws {
        try await occurrence?.upsertEventOccurrence(
            EventOccurrence(eventId: eventId, date: day, status: .completed, linkedLogId: log))
    }

    /// The day's meals, one per planned meal (a few skipped), each made from its
    /// event's template near its time and linked to it. With no meal plan, three or
    /// four meals from random templates.
    private func seedDayMeals(
        _ day: Date, _ mealEvents: [ScheduledEvent], _ templates: [MealTemplate], _ p: UserProfile,
        alwaysOnTarget: Bool, link linking: Bool, now: Date, rng: inout SeededRNG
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

        struct Slot { let name: String; let at: Date; let template: MealTemplate; let eventId: String? }
        var slots: [Slot] = []
        if mealEvents.isEmpty {
            for i in 0..<(3 + rng.nextInt(bound: 2)) {
                let t = templates[rng.nextInt(bound: templates.count)]
                let at = cal.date(bySettingHour: 8 + i * 4, minute: rng.nextInt(bound: 60), second: 0, of: day)!
                slots.append(Slot(name: t.name, at: at, template: t, eventId: nil))
            }
        } else {
            for ev in mealEvents {
                let jitter = rng.nextInt(bound: 40)
                guard alwaysOnTarget || rng.nextInt(bound: 10) != 0 else { continue }   // a missed meal
                let t = templates.first { $0.id == ev.templateId } ?? templates[rng.nextInt(bound: templates.count)]
                let time = cal.dateComponents([.hour, .minute], from: ev.scheduledAt)
                let at = cal.date(bySettingHour: time.hour ?? 12, minute: time.minute ?? 0, second: 0, of: day)!
                    .addingTimeInterval(Double(jitter) * 60)
                slots.append(Slot(name: ev.title, at: at, template: t, eventId: ev.id))
            }
        }

        struct PlannedItem {
            let slot: Int; let food: FoodItem; let amount: Double
        }
        var planned: [PlannedItem] = []
        for (i, slot) in slots.enumerated() {
            for item in slot.template.items {
                if let f = try await food.food(byId: item.foodId) {
                    planned.append(PlannedItem(slot: i, food: f, amount: item.amount * (0.9 + rng.nextDouble() * 0.2)))
                }
            }
        }
        // Today's later meals haven't happened yet (TS-4). Drawn first, dropped
        // after, so the random sequence (and every other day) stays the same.
        planned.removeAll { slots[$0.slot].at > now }
        guard !planned.isEmpty else { return }

        let rawKcal = planned.reduce(0.0) { $0 + $1.food.kcalPerUnit * $1.amount }
        let scale = rawKcal <= 0 ? 1.0 : targetKcal / rawKcal

        var mealIds: [Int: String] = [:]
        for item in planned {
            var mealId = mealIds[item.slot]
            if mealId == nil {
                let slot = slots[item.slot]
                let id = UUID().uuidString
                mealId = id
                mealIds[item.slot] = id
                try await meal.insertMeal(Meal(
                    id: id, date: dateInt, name: slot.name,
                    createdAt: slot.at, updatedAt: slot.at, loggedAt: slot.at,
                    sourceEventId: linking ? slot.eventId : nil
                ))
                if linking, let eventId = slot.eventId {
                    try await link(eventId, on: LocalDate(day, calendar: cal), log: id)
                }
            }
            let amount = item.amount * scale
            try await meal.insertMealItem(MealItem(
                id: UUID().uuidString, mealId: mealId!,
                foodId: item.food.id, amount: amount,
                kcal: item.food.kcalPerUnit * amount,
                protein: item.food.proteinPerUnit * amount,
                carbs: item.food.carbsPerUnit * amount,
                fat: item.food.fatPerUnit * amount
            ))
        }
    }

    /// One finished session from `template`, starting near `plannedAt`'s time on
    /// `day`. Nil when it would not have ended yet (TS-4) or the template is empty.
    private func seedSession(
        _ day: Date, _ template: WorkoutTemplate, at plannedAt: Date,
        _ progress: Double, source: String?, now: Date, rng: inout SeededRNG
    ) async throws -> String? {
        let cal = Calendar.wellnessGregorian
        let rows = try await workoutTemplate.templateExercises(byTemplateId: template.id)
        guard !rows.isEmpty else { return nil }

        let time = cal.dateComponents([.hour, .minute], from: plannedAt)
        let startedAt = cal.date(bySettingHour: time.hour ?? 18, minute: time.minute ?? 0, second: 0, of: day)!
            .addingTimeInterval(Double(rng.nextInt(bound: 30)) * 60)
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
        guard endedAt <= now else { return nil }
        try await workoutSession.insertWorkoutSession(WorkoutSession(
            id: sessionId, templateId: template.id,
            startedAt: startedAt, endedAt: endedAt, sourceEventId: source, sets: sets
        ))
        for s in sets {
            try await workoutSession.insertSetEntry(s)
        }
        return sessionId
    }

    /// The night ending on `day`'s morning; returns its id.
    @discardableResult
    private func seedNight(_ day: Date, guaranteedGood: Bool, source: String?, now: Date,
                           rng: inout SeededRNG) async throws -> String {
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
            quality: 2 + rng.nextInt(bound: 4),
            sourceEventId: source
        )
        try await sleep.insertSleepEntry(entry)
        return entry.id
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
