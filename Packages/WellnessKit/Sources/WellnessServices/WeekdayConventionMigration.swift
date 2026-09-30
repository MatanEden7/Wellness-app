import Foundation
import WellnessModels
import WellnessPersistence

/// Moves weekly events created before 5.5 onto the Calendar-native weekday
/// convention (1–7, 1 = Sunday; CAL-1).
///
/// Before 5.5 the calendar sheet's picker stored 0–6 while the schedule generator
/// stored 1–7. 5.5 reads 1–7 everywhere, so without this every user-created weekly
/// event on an existing install would jump one day later.
///
/// Rule: an event is legacy 0-based when it contains day 0, or when it wasn't
/// produced by the generator (its template isn't a generated one). Generated events
/// already use 1–7 and are left alone. The one ambiguous case: a user-created event
/// built from a generated template, with no Sunday, is treated as generated.
public enum WeekdayConventionMigration {
    public static let currentVersion = 1
    public static let versionKey = "weekday_convention_version"
    /// Backups older than this carry sheet-created events in the legacy convention.
    public static let firstBackupVersionWithNativeWeekdays = "1.5.0"

    public static func migrated(_ event: ScheduledEvent, generatedTemplateIds: Set<String>) -> ScheduledEvent? {
        guard event.recurrenceType == .weekly, !event.recurrenceDays.isEmpty,
              event.recurrenceDays.allSatisfy({ (0...6).contains($0) }) else { return nil }
        let isGenerated = event.templateId.map(generatedTemplateIds.contains) ?? false
        guard event.recurrenceDays.contains(0) || !isGenerated else { return nil }
        var copy = event
        copy.recurrenceDays = event.recurrenceDays.map { $0 + 1 }
        return copy
    }

    public static func isLegacyBackup(version: String) -> Bool {
        version.compare(firstBackupVersionWithNativeWeekdays, options: .numeric) == .orderedAscending
    }

    public static func markDone(_ defaults: UserDefaults = .standard) {
        defaults.set(currentVersion, forKey: versionKey)
    }

    /// Returns the number of events rewritten.
    @discardableResult
    public static func runIfNeeded(
        events: any ScheduledEventStore,
        workoutTemplates: any WorkoutTemplateStore,
        mealTemplates: any MealTemplateStore,
        defaults: UserDefaults = .standard
    ) async throws -> Int {
        guard defaults.integer(forKey: versionKey) < currentVersion else { return 0 }
        let generated = Set(try await workoutTemplates.allWorkoutTemplates().filter { $0.origin == .generated }.map(\.id))
            .union(try await mealTemplates.allMealTemplates().filter { $0.origin == .generated }.map(\.id))
        var count = 0
        for event in try await events.allScheduledEvents() {
            guard let fixed = migrated(event, generatedTemplateIds: generated) else { continue }
            try await events.updateScheduledEvent(fixed)
            count += 1
        }
        markDone(defaults)
        return count
    }
}
