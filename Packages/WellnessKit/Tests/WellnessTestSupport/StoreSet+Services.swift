import Foundation
import WellnessServices

extension StoreSet {
    /// A `BackupService` over every store in the set (occurrences included).
    public func backupService(prefs: Preferences? = nil) -> BackupService {
        BackupService(
            food: foods, meal: meals, mealTemplate: mealTemplates, exercise: exercises,
            workoutTemplate: workoutTemplates, workoutSession: sessions, sleep: sleep,
            bodyWeight: bodyWeight, event: events, profile: profile,
            occurrence: occurrences, prefs: prefs, water: water,
            fasting: fasting, measurements: measurements)
    }

    #if DEBUG
    /// A `DemoSeedService` over every store in the set.
    public func demoSeedService(prefs: Preferences) -> DemoSeedService {
        DemoSeedService(
            food: foods, meal: meals, mealTemplate: mealTemplates, exercise: exercises,
            workoutTemplate: workoutTemplates, workoutSession: sessions, sleep: sleep,
            bodyWeight: bodyWeight, event: events, profile: profile,
            occurrence: occurrences, prefs: prefs)
    }
    #endif
}
