import Foundation
import Testing
import WellnessModels
import WellnessPersistence
@testable import WellnessServices

@Suite("Weekday convention migration (CAL-1 upgrade path)")
struct WeekdayConventionMigrationTests {
    private let at = Date(timeIntervalSince1970: 1_790_000_000)

    private func weekly(_ id: String, _ days: [Int], template: String? = nil) -> ScheduledEvent {
        ScheduledEvent(id: id, title: id, type: .workout, scheduledAt: at,
                       recurrenceType: .weekly, recurrenceDays: days, templateId: template)
    }

    @Test("sheet-created events shift to 1–7; generated events and non-weekly events don't")
    func rule() {
        let gen: Set<String> = ["gen-t"]
        #expect(WeekdayConventionMigration.migrated(weekly("u", [1, 3, 5]), generatedTemplateIds: gen)?.recurrenceDays == [2, 4, 6])
        #expect(WeekdayConventionMigration.migrated(weekly("u0", [0, 6], template: "gen-t"), generatedTemplateIds: gen)?.recurrenceDays == [1, 7])
        #expect(WeekdayConventionMigration.migrated(weekly("g", [2, 4, 6], template: "gen-t"), generatedTemplateIds: gen) == nil)
        #expect(WeekdayConventionMigration.migrated(weekly("g7", [7]), generatedTemplateIds: gen) == nil)
        var daily = weekly("d", [])
        daily.recurrenceType = .daily
        #expect(WeekdayConventionMigration.migrated(daily, generatedTemplateIds: gen) == nil)
    }

    @Test("backup versions before 1.5.0 are legacy")
    func backupVersions() {
        #expect(WeekdayConventionMigration.isLegacyBackup(version: "1.4.0"))
        #expect(WeekdayConventionMigration.isLegacyBackup(version: "1.0.0"))
        #expect(!WeekdayConventionMigration.isLegacyBackup(version: "1.5.0"))
        #expect(!WeekdayConventionMigration.isLegacyBackup(version: "1.10.0"))
    }

    @Test("runs once against the real store")
    func runsOnce() async throws {
        let store = SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
        try await store.insertScheduledEvent(weekly("mine", [1, 3]))
        let name = "weekday-mig-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)

        #expect(try await WeekdayConventionMigration.runIfNeeded(
            events: store, workoutTemplates: store, mealTemplates: store, defaults: defaults) == 1)
        #expect(try await store.scheduledEvent(byId: "mine")?.recurrenceDays == [2, 4])
        #expect(try await WeekdayConventionMigration.runIfNeeded(
            events: store, workoutTemplates: store, mealTemplates: store, defaults: defaults) == 0)
    }
}
