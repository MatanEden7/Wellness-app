import Testing
import Foundation
import SwiftData
import WellnessModels
@testable import WellnessPersistence
@testable import WellnessServices

// Regressions for the backup/preferences audit (BAK-1…6, DOM-8, SYNC-6, SEC-2, GAP-1).

private func makeService(
    _ store: SwiftDataStore, prefs: Preferences? = nil
) -> BackupService {
    BackupService(
        food: store, meal: store, mealTemplate: store, exercise: store,
        workoutTemplate: store, workoutSession: store, sleep: store,
        bodyWeight: store, event: store, profile: store, prefs: prefs)
}

private func newStore() throws -> (SwiftDataStore, ModelContainer) {
    let container = try WellnessContainer.create(inMemory: true)
    return (SwiftDataStore(modelContainer: container), container)
}

private func json(_ object: Any) throws -> Data {
    try JSONSerialization.data(withJSONObject: object)
}

private let fixedNow = Date(timeIntervalSince1970: 1_780_000_000)

private func event(_ id: String) -> ScheduledEvent {
    ScheduledEvent(id: id, title: id, type: .workout, scheduledAt: fixedNow)
}

// MARK: - BAK-1 / BAK-2 / BAK-3

@Suite("Backup import")
struct BackupImportTests {

    @Test("non-backup JSON throws instead of crashing")
    func invalidFormat() async throws {
        let (store, _) = try newStore()
        let service = makeService(store)
        for bad in [Data("not json".utf8), try json([1, 2, 3]), try json(["data": 5]), try json(["foo": "bar"])] {
            await #expect(throws: BackupError.invalidFormat) { try await service.importFromJSON(bad) }
        }
    }

    @Test("a backup from a newer major version is refused")
    func newerVersion() async throws {
        let (store, _) = try newStore()
        await #expect(throws: BackupError.unsupportedVersion("9.0.0")) {
            try await makeService(store).importFromJSON(try json(["version": "9.0.0", "data": [String: Any]()]))
        }
    }

    @Test("a backup without a calendar leaves existing events alone")
    func missingEventsKeyKeepsCalendar() async throws {
        let (store, _) = try newStore()
        try await store.insertScheduledEvent(event("keep-me"))
        let old = try json(["version": "1.1.0", "data": ["foods": [[String: Any]]()]])   // pre-1.2.0: no events key
        try await makeService(store).importFromJSON(old)
        #expect(try await store.allScheduledEvents().map(\.id) == ["keep-me"])
    }

    @Test("a backup WITH a calendar replaces it, via tombstones rather than hard deletes")
    func eventsReplacedWithTombstones() async throws {
        let (store, container) = try newStore()
        try await store.insertScheduledEvent(event("gone"))
        try await store.insertScheduledEvent(event("stays"))
        let backup = try json(["version": "1.5.0", "data": ["scheduledEvents": [[
            "id": "stays", "title": "stays", "type": "workout",
            "scheduledAt": "2026-06-01T10:00:00Z", "status": "planned", "recurrenceType": "none",
        ]]]])
        try await makeService(store).importFromJSON(backup)

        #expect(try await store.allScheduledEvents().map(\.id) == ["stays"])
        // "gone" still exists as a tombstone: the deletion can propagate (SYNC-6).
        let rows = try ModelContext(container).fetch(FetchDescriptor<SDScheduledEvent>())
        let gone = try #require(rows.first { $0.uid == "gone" })
        #expect(gone.syncDeletedAt != nil)
    }

    @Test("a bad profile aborts the import before anything is written")
    func badProfileWritesNothing() async throws {
        let (store, _) = try newStore()
        try await store.insertScheduledEvent(event("existing"))
        let backup = try json(["version": "1.5.0", "data": [
            "foods": [["id": "f1", "name": "Rice"]],
            "scheduledEvents": [[String: Any]](),
            "profile": "{ this is not json",
        ] as [String: Any]])
        await #expect(throws: (any Error).self) { try await makeService(store).importFromJSON(backup) }
        #expect(try await store.allFoods().isEmpty)                                // nothing half-restored
        #expect(try await store.allScheduledEvents().map(\.id) == ["existing"])    // calendar untouched
    }

    @Test("an old profile missing newer fields still decodes (DOM-8)")
    func tolerantProfile() throws {
        let p = try JSONDecoder().decode(UserProfile.self, from: Data(#"{"sex":"female","ageYears":41}"#.utf8))
        #expect(p.sex == "female")
        #expect(p.ageYears == 41)
        #expect(p.dietType == "omnivore")
        #expect(p.equipment.isEmpty)
        // And unknown extra keys from a newer app are ignored.
        _ = try JSONDecoder().decode(UserProfile.self, from: Data(#"{"sex":"male","futureField":1}"#.utf8))
    }

    @Test("favorites survive an export/import round trip (BAK-4)")
    func favoritesRoundTrip() async throws {
        let (source, _) = try newStore()
        try await source.insertMealTemplate(MealTemplate(id: "mt", name: "Fav meal", isFavorite: true))
        try await source.insertWorkoutTemplate(WorkoutTemplate(id: "wt", name: "Fav workout", isFavorite: true))
        let data = try await makeService(source).exportToJSON()

        let (target, _) = try newStore()
        // Existing, un-favorited copies get overwritten by the restore.
        try await target.insertMealTemplate(MealTemplate(id: "mt", name: "x"))
        try await makeService(target).importFromJSON(data)
        #expect(try await target.mealTemplate(byId: "mt")?.isFavorite == true)
        #expect(try await target.workoutTemplate(byId: "wt")?.isFavorite == true)
    }

    @Test("timestamps keep sub-second precision through a round trip (BAK-6)")
    func fractionalSeconds() async throws {
        let (source, _) = try newStore()
        let logged = Date(timeIntervalSince1970: 1_780_000_000.375)
        try await source.insertMeal(Meal(id: "m", date: 20260601, name: "x", createdAt: logged, loggedAt: logged))
        let data = try await makeService(source).exportToJSON()
        let (target, _) = try newStore()
        try await makeService(target).importFromJSON(data)
        let meal = try #require(try await target.allMeals().first)
        #expect(abs(meal.loggedAt!.timeIntervalSince(logged)) < 0.001)
    }
}

// MARK: - SEC-2: export file

@Suite("Backup export file")
struct BackupExportFileTests {
    @Test("written under a dated name, readable back, and removable")
    func exportFile() async throws {
        let (store, _) = try newStore()
        try await store.insertFood(FoodItem(id: "f", name: "Rice", unit: "100g",
                                            kcalPerUnit: 1, proteinPerUnit: 1, carbsPerUnit: 1, fatPerUnit: 1))
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let dir = URL.temporaryDirectory.appending(path: "export-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let url = try await makeService(store).exportToTemporaryFile(directory: dir, now: fixedNow, calendar: utc)
        #expect(url.lastPathComponent == "wellness-backup-2026-05-28.json")
        #expect(try Data(contentsOf: url).isEmpty == false)

        BackupService.removeExportFile(url)
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }
}

// MARK: - BAK-5 / BAK-6: preferences

@Suite("Preferences backup")
struct PreferencesBackupTests {
    private func makePrefs() -> (Preferences, UserDefaults) {
        let defaults = UserDefaults(suiteName: "prefs-\(UUID())")!
        return (Preferences(defaults: defaults), defaults)
    }

    @Test("only the app's own keys are exported")
    func noSystemKeys() {
        let (prefs, defaults) = makePrefs()
        defaults.set(["en-US"], forKey: "AppleLanguages")
        defaults.set("en_US", forKey: "AppleLocale")
        defaults.set("someone-elses", forKey: "unrelated_key")
        prefs.calorieOverride = 2500
        let keys = Set(prefs.encodeAll().keys)
        #expect(keys == ["calorie_goal_override"])
    }

    @Test("a restore ignores keys it doesn't own")
    func restoreIgnoresForeignKeys() {
        let (prefs, defaults) = makePrefs()
        prefs.restoreAll(from: [
            "AppleLanguages": ["t": "s", "v": "he"],
            "calorie_goal_override": ["t": "d", "v": 1800.0],
        ])
        #expect(defaults.string(forKey: "AppleLanguages") == nil)
        #expect(prefs.calorieOverride == 1800)
    }

    @Test("ints and bools keep their type, even for 0 and 1")
    func typesSurvive() {
        let (prefs, _) = makePrefs()
        prefs.defaultRestTimeSeconds = 1          // an Int that `is Bool` would mistake for true
        prefs.restTimerSoundEnabled = false
        prefs.restTimerVolume = 1                 // a Double that looks like an Int/Bool
        let encoded = prefs.encodeAll()
        let (restored, _) = makePrefs()
        restored.restoreAll(from: encoded)
        #expect(restored.defaultRestTimeSeconds == 1)
        #expect(restored.restTimerSoundEnabled == false)
        #expect(restored.restTimerVolume == 1)
        #expect((encoded["default_rest_time"] as? [String: Any])?["t"] as? String == "i")
        #expect((encoded["rest_timer_sound_enabled"] as? [String: Any])?["t"] as? String == "b")
    }

    @Test("appearance mode round-trips and removeAll clears it")
    func appearanceAndReset() {
        let (prefs, _) = makePrefs()
        prefs.appearanceMode = .dark
        let (restored, _) = makePrefs()
        restored.restoreAll(from: prefs.encodeAll())
        #expect(restored.appearanceMode == .dark)
        restored.removeAll()
        #expect(restored.appearanceMode == .system)
    }
}

// MARK: - GAP-1: logging body weight (the App Intent's rule)

@Suite("Body-weight logging")
struct BodyWeightLoggingTests {
    @Test("records an in-range weight at the given time")
    func records() async throws {
        let store = InMemoryBodyWeightStore()
        try await BodyWeightLogging.record(weightKg: 82, store: store, now: fixedNow)
        let entries = try await store.allBodyWeightEntries()
        #expect(entries.count == 1)
        #expect(entries.first?.kg == 82)
        #expect(entries.first?.recordedAt == fixedNow)
    }

    @Test("rejects anything outside 20–400 kg without storing")
    func rejects() async throws {
        let store = InMemoryBodyWeightStore()
        for bad in [0.0, 19.99, 400.01, -5, .infinity, .nan] {
            await #expect(throws: BodyWeightLogging.LoggingError.outOfRange) {
                try await BodyWeightLogging.record(weightKg: bad, store: store, now: fixedNow)
            }
        }
        try await BodyWeightLogging.record(weightKg: 20, store: store, now: fixedNow)
        try await BodyWeightLogging.record(weightKg: 400, store: store, now: fixedNow)
        #expect(try await store.allBodyWeightEntries().count == 2)
    }
}
