import Foundation
import WellnessModels
import WellnessCatalog
import WellnessDomain
import WellnessPersistence
import WellnessServices
import WellnessStores
import WellnessUI

/// First-run content generation: catalog rows, templates, and (optionally) the
/// calendar schedule.
///
/// "Set up" means the `SetupFlags` version flag is written, and that happens only
/// after every step has succeeded — not "the foods table isn't empty", which a
/// crash mid-seed or a profile reset would leave wrong forever (SET-1). Every
/// step is idempotent (catalog rows are upserted by stable id; generated
/// templates are replaced), so a retry after a failure or a kill converges.
@MainActor
struct SetupCoordinator {
    let food: any FoodStore
    let exercise: any ExerciseStore
    let workoutTemplate: any WorkoutTemplateStore
    let mealTemplate: any MealTemplateStore
    let event: any ScheduledEventStore
    let stores: AppStores
    let progress: SetupProgress
    var defaults: UserDefaults = .standard

    /// Runs setup if there is a profile and setup hasn't completed. Returns true
    /// when the app is set up afterwards.
    @discardableResult
    func seedIfNeeded() async -> Bool {
        guard stores.profile.hasProfile else { return false }
        if SetupFlags.isSetupComplete(defaults) { return true }
        // One run at a time: onChange(hasProfile) and the launch check can both
        // fire, and the debug demo seeder must not race this (SET-10).
        guard progress.phase != .running else { return false }
        guard let profile = stores.profile.profile else { return false }

        progress.phase = .running
        let language = SetupFlags.resolvedContentLanguage(defaults)
        Log.setup.info("setup starting, language \(language.rawValue, privacy: .public)")

        do {
            for starter in Catalog.foods {
                try await food.insertFood(starter.toFoodItem(language: language))
            }
            // The Tzameret foods (~4,100) go in as one batch, one save.
            try await food.insertFoods(TzameretFoodMigration.seedFoods(language: language))
            TzameretFoodMigration.markSeeded(defaults)
            for starter in Catalog.exercises {
                try await exercise.insertExercise(starter.toExercise(language: language))
            }

            let regen = ContentRegenerationService(
                food: food, mealTemplate: mealTemplate,
                workoutTemplate: workoutTemplate, exercise: exercise, event: event
            )
            let result = try await regen.regenerateDetailed(profile: profile, language: language)

            if SetupFlags.wantsSchedule(defaults), !result.scheduleRebuilt {
                let existing = try await event.allScheduledEvents()
                let gen = CalendarScheduleGenerator(profile: profile, language: language)
                let events = gen.buildSchedule(
                    workoutTemplates: result.workouts, mealTemplates: result.meals,
                    includeSleep: !existing.contains { $0.type == .sleep },
                    makeId: { UUID().uuidString }
                )
                // Only the areas chosen in onboarding get a plan (L14).
                let areas = AreaChoices.effective(stored: Preferences(defaults: defaults).areaChoices)
                for ev in areas.plan(events) { try await event.insertScheduledEvent(ev) }
            }

            SetupFlags.markSetupComplete(defaults)
            await stores.loadAll()
            await stores.calendar.rescheduleNotifications()
            progress.phase = .idle
            return true
        } catch {
            Log.setup.error("setup failed: \(error.localizedDescription, privacy: .public)")
            progress.phase = .failed
            return false
        }
    }
}
