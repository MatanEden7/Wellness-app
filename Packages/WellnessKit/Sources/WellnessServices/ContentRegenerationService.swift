import Foundation
import WellnessModels
import WellnessCatalog
import WellnessDomain
import WellnessPersistence

public struct RegenerationPreview: Sendable {
    public let mealTemplates: Int
    public let workoutTemplates: Int
    public var isEmpty: Bool { mealTemplates == 0 && workoutTemplates == 0 }
}

public struct ContentRegenerationService: Sendable {
    private let food: any FoodStore
    private let mealTemplate: any MealTemplateStore
    private let workoutTemplate: any WorkoutTemplateStore
    private let exercise: any ExerciseStore
    private let event: (any ScheduledEventStore)?
    private let preferences: Preferences

    /// - Parameter event: When supplied, calendar events that pointed at a
    ///   replaced template are rebuilt against the new templates instead of
    ///   being left with dangling `templateId`s (SET-6).
    public init(
        food: any FoodStore,
        mealTemplate: any MealTemplateStore,
        workoutTemplate: any WorkoutTemplateStore,
        exercise: any ExerciseStore,
        event: (any ScheduledEventStore)? = nil,
        preferences: Preferences = Preferences()
    ) {
        self.preferences = preferences
        self.food = food
        self.mealTemplate = mealTemplate
        self.workoutTemplate = workoutTemplate
        self.exercise = exercise
        self.event = event
    }

    public func preview() async throws -> RegenerationPreview {
        let meals = try await mealTemplate.allMealTemplates()
            .filter { ProfileFit.isReplaceable($0.origin) }.count
        let workouts = try await workoutTemplate.allWorkoutTemplates()
            .filter { ProfileFit.isReplaceable($0.origin) }.count
        return RegenerationPreview(mealTemplates: meals, workoutTemplates: workouts)
    }

    public struct Result: Sendable {
        public let count: Int
        public let workouts: [CalendarScheduleGenerator.WorkoutTemplateRef]
        public let meals: [CalendarScheduleGenerator.MealTemplateRef]
        /// True when events pointing at replaced templates were rebuilt.
        public let scheduleRebuilt: Bool
    }

    @discardableResult
    public func regenerate(
        profile: UserProfile,
        language: AppLanguage,
        now: Date = .now,
        makeId: @Sendable () -> String = { UUID().uuidString }
    ) async throws -> Int {
        try await regenerateDetailed(profile: profile, language: language, now: now, makeId: makeId).count
    }

    public func regenerateDetailed(
        profile: UserProfile,
        language: AppLanguage,
        now: Date = .now,
        makeId: @Sendable () -> String = { UUID().uuidString }
    ) async throws -> Result {
        // Snapshot what is about to be replaced: ids (so events pointing at
        // them can be repaired) and favorites (so they survive, SET-6). The
        // generators are deterministic in order for a given profile, so
        // favorites are carried over by position, never by (translated) name.
        let oldMeals = try await mealTemplate.allMealTemplates()
            .filter { ProfileFit.isReplaceable($0.origin) }
        let oldWorkouts = try await workoutTemplate.allWorkoutTemplates()
            .filter { ProfileFit.isReplaceable($0.origin) }
        let oldIds = Set(oldMeals.map(\.id)).union(oldWorkouts.map(\.id))

        try await deleteReplaceableMealTemplates()
        try await deleteReplaceableWorkoutTemplates()

        let allFoods = try await food.allFoods()
        let allExercises = try await exercise.allExercises()

        let catalogNameById = Dictionary(
            uniqueKeysWithValues: Catalog.foods.map { ($0.id, $0.name) }
        )

        var counter = 0

        let mealGen = MealTemplateGenerator(profile: profile, language: language)
        let mealResults = mealGen.generateTemplates(
            availableFoods: allFoods,
            catalogNameById: catalogNameById,
            makeId: makeId
        )
        var newMealRefs: [CalendarScheduleGenerator.MealTemplateRef] = []
        for (i, result) in mealResults.enumerated() {
            var t = result.template
            t.items = result.items
            if i < oldMeals.count { t.isFavorite = oldMeals[i].isFavorite }
            try await mealTemplate.insertMealTemplate(t)
            for item in result.items {
                try await mealTemplate.insertMealTemplateItem(item)
            }
            newMealRefs.append(.init(id: t.id, name: t.name, origin: t.origin, slot: t.slot))
            counter += 1
        }

        let workoutGen = WorkoutTemplateGenerator(
            profile: profile, language: language,
            sessionSeconds: preferences.sessionLengthMinutes * 60
        )
        let workoutResults = workoutGen.generateTemplates(
            allExercises: allExercises,
            makeId: makeId
        )
        var newWorkoutRefs: [CalendarScheduleGenerator.WorkoutTemplateRef] = []
        for (i, (template, exercises)) in workoutResults.enumerated() {
            var t = template
            t.exercises = exercises
            if i < oldWorkouts.count { t.isFavorite = oldWorkouts[i].isFavorite }
            try await workoutTemplate.insertWorkoutTemplate(t)
            for ex in exercises {
                try await workoutTemplate.insertTemplateExercise(ex)
            }
            newWorkoutRefs.append(.init(id: t.id, name: t.name, origin: t.origin, kind: t.kind))
            counter += 1
        }

        let rebuilt = try await repairEvents(
            oldTemplateIds: oldIds, workouts: newWorkoutRefs, meals: newMealRefs,
            profile: profile, language: language, now: now, makeId: makeId
        )

        return Result(count: counter, workouts: newWorkoutRefs, meals: newMealRefs, scheduleRebuilt: rebuilt)
    }

    /// Events tied to a template that no longer exists are stale by
    /// definition. Drop them and lay down a fresh schedule against the new
    /// templates (no second sleep reminder — that event has no template and
    /// survives). Events not tied to a replaced template are never touched.
    private func repairEvents(
        oldTemplateIds: Set<String>,
        workouts: [CalendarScheduleGenerator.WorkoutTemplateRef],
        meals: [CalendarScheduleGenerator.MealTemplateRef],
        profile: UserProfile,
        language: AppLanguage,
        now: Date,
        makeId: @Sendable () -> String
    ) async throws -> Bool {
        guard let event else { return false }
        let stale = try await event.allScheduledEvents().filter {
            $0.templateId.map(oldTemplateIds.contains) == true
        }
        guard !stale.isEmpty else { return false }
        for e in stale { try await event.deleteScheduledEvent(id: e.id) }

        let gen = CalendarScheduleGenerator(profile: profile, language: language)
        let fresh = gen.buildSchedule(
            workoutTemplates: workouts, mealTemplates: meals,
            now: now, includeSleep: false, makeId: makeId
        )
        for e in fresh { try await event.insertScheduledEvent(e) }
        return true
    }

    private func deleteReplaceableMealTemplates() async throws {
        let all = try await mealTemplate.allMealTemplates()
        for t in all where ProfileFit.isReplaceable(t.origin) {
            try await mealTemplate.deleteMealTemplate(id: t.id)
        }
    }

    private func deleteReplaceableWorkoutTemplates() async throws {
        let all = try await workoutTemplate.allWorkoutTemplates()
        for t in all where ProfileFit.isReplaceable(t.origin) {
            try await workoutTemplate.deleteWorkoutTemplate(id: t.id)
        }
    }
}
