import Foundation
import WellnessModels
import WellnessPersistence

public enum BackupError: Error, Equatable, Sendable {
    /// Not a backup file at all (wrong JSON shape, or not JSON).
    case invalidFormat
    /// Written by a newer app than this one.
    case unsupportedVersion(String)
}

public struct BackupService: Sendable {
    /// 1.9.0 (L11): recipes — a food plus a meal template with `origin == "recipe"`
    /// holding the ingredients. No new keys, so every older backup still imports.
    /// 1.10.0 (F5, Pro): `fastingSessions` and `bodyMeasurements`. Measurements go
    /// without their photo ids: progress photos never leave the device, so the file
    /// holds no photo and no pointer to one. A restore keeps the photos an entry
    /// with the same id already has on this device. Older apps ignore both keys.
    /// 1.11.0 (F6): the Custom Home layout, `preferences.home_layout` (JSON text).
    /// Older apps ignore the key; older files simply have none (Home stays as it is).
    /// 1.12.0 (F6): the layout's text is format 2 (rows of single widgets). A 1.11.0
    /// file's format 1 layout is moved to rows when read (`HomeLayout.decoded`).
    public static let currentVersion = "1.12.0"
    public static let supportedMajorVersion = 1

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
    private let prefs: Preferences?
    private let water: (any WaterStore)?
    private let fasting: (any FastingStore)?
    private let measurements: (any BodyMeasurementStore)?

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
        prefs: Preferences? = nil,
        water: (any WaterStore)? = nil,
        fasting: (any FastingStore)? = nil,
        measurements: (any BodyMeasurementStore)? = nil
    ) {
        self.food = food; self.meal = meal; self.mealTemplate = mealTemplate
        self.exercise = exercise; self.workoutTemplate = workoutTemplate
        self.workoutSession = workoutSession; self.sleep = sleep
        self.bodyWeight = bodyWeight; self.event = event
        self.profile = profile; self.occurrence = occurrence; self.prefs = prefs
        self.water = water
        self.fasting = fasting
        self.measurements = measurements
    }

    // MARK: - Export

    public func exportToJSON() async throws -> Data {
        let foods = try await food.allFoods()
        let meals = try await meal.allMeals()
        let mealItems = meals.flatMap(\.items)
        let mealTemplates = try await mealTemplate.allMealTemplates()
        let mealTemplateItems = mealTemplates.flatMap(\.items)
        let exercises = try await exercise.allExercises()
        let workoutTemplates = try await workoutTemplate.allWorkoutTemplates()
        let templateExercises = workoutTemplates.flatMap(\.exercises)
        let sessions = try await workoutSession.allWorkoutSessions()
        let setEntries = sessions.flatMap(\.sets)
        let sleepEntries = try await sleep.allSleepEntries()
        let bodyWeightEntries = try await bodyWeight.allBodyWeightEntries()
        let events = try await event.allScheduledEvents()
        let occurrences = try await occurrence?.allEventOccurrences() ?? []
        let userProfile = try await profile.profile()
        let waterDays = try await water?.allWaterDays() ?? []
        let fasts = try await fasting?.allFastingSessions() ?? []
        let bodyMeasurements = try await measurements?.allBodyMeasurements() ?? []

        var data: [String: Any] = [
            "foods": foods.map { encode($0) },
            "meals": meals.map { encodeMeal($0) },
            "mealItems": mealItems.map { encode($0) },
            "mealTemplates": mealTemplates.map { encodeMealTemplate($0) },
            "mealTemplateItems": mealTemplateItems.map { encode($0) },
            "exercises": exercises.map { encode($0) },
            "workoutTemplates": workoutTemplates.map { encodeWorkoutTemplate($0) },
            "templateExercises": templateExercises.map { encode($0) },
            "workoutSessions": sessions.map { encodeSession($0) },
            "setEntries": setEntries.map { encode($0) },
            "sleepEntries": sleepEntries.map { encode($0) },
            "bodyWeightEntries": bodyWeightEntries.map { encode($0) },
            "scheduledEvents": events.map { encode($0) },
            // Per-day completions/skips of recurring events (v1.5+).
            "eventOccurrences": occurrences.sorted { $0.id < $1.id }.map { encode($0) },
            // Glasses of water per day (v1.8+, W3).
            "waterDays": waterDays.sorted { $0.date < $1.date }.map { encode($0) },
            // Fasts and body measurements (v1.10+, F5). No photos: see `currentVersion`.
            "fastingSessions": fasts.sorted { $0.startedAt < $1.startedAt }.map { encode($0) },
            "bodyMeasurements": bodyMeasurements.sorted { $0.recordedAt < $1.recordedAt }.map { encode($0) },
        ]

        if let p = userProfile {
            let profileData = try JSONEncoder().encode(p)
            data["profile"] = String(data: profileData, encoding: .utf8)
        }

        if let prefs {
            data["preferences"] = prefs.encodeAll()
        }

        let envelope: [String: Any] = [
            "version": Self.currentVersion,
            "exportedAt": isoString(.now),
            "data": data,
        ]

        return try JSONSerialization.data(withJSONObject: envelope, options: [.sortedKeys, .prettyPrinted])
    }

    /// Writes the export to a temp file readable only while the device is
    /// unlocked (`.completeFileProtection`). The caller must delete it once the
    /// share sheet is dismissed (`removeExportFile`). The file is plaintext JSON
    /// of health data: the UI tells the user it is not encrypted (SEC-2).
    public func exportToTemporaryFile(
        directory: URL = FileManager.default.temporaryDirectory,
        now: Date = .now,
        calendar: Calendar = .current
    ) async throws -> URL {
        let data = try await exportToJSON()
        let c = calendar.dateComponents([.year, .month, .day], from: now)
        let stamp = String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        let url = directory.appending(path: "wellness-backup-\(stamp).json")
        #if os(iOS)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: url, options: [.atomic])
        #endif
        return url
    }

    public static func removeExportFile(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: - Import

    /// Decodes everything first, then writes. Any decode or format failure aborts
    /// before the first write, so a bad file can no longer leave a half-restored
    /// database (BAK-3); a non-backup file throws instead of crashing (BAK-1).
    public func importFromJSON(_ jsonData: Data) async throws {
        guard let root = (try? JSONSerialization.jsonObject(with: jsonData)) as? [String: Any],
              let data = root["data"] as? [String: Any]
        else { throw BackupError.invalidFormat }

        // Files without a version predate versioning; treat them as version 1.
        let version = root["version"] as? String ?? "\(Self.supportedMajorVersion).0.0"
        let major = Int(version.split(separator: ".").first ?? "") ?? Self.supportedMajorVersion
        guard major <= Self.supportedMajorVersion else { throw BackupError.unsupportedVersion(version) }

        // --- decode (no side effects) ---
        var decodedProfile: UserProfile?
        if let profileJson = data["profile"] as? String {
            guard let profileData = profileJson.data(using: .utf8) else { throw BackupError.invalidFormat }
            decodedProfile = try JSONDecoder().decode(UserProfile.self, from: profileData)
        }
        let foods = readArray(data, "foods", decodeFoodItem)
        let meals = readArray(data, "meals", decodeMeal)
        let mealItems = readArray(data, "mealItems", decodeMealItem)
        let mealTemplates = readArray(data, "mealTemplates", decodeMealTemplate)
        let mealTemplateItems = readArray(data, "mealTemplateItems", decodeMealTemplateItem)
        let exercises = readArray(data, "exercises", decodeExercise)
        let workoutTemplates = readArray(data, "workoutTemplates", decodeWorkoutTemplate)
        let templateExercises = readArray(data, "templateExercises", decodeTemplateExercise)
        let sessions = readArray(data, "workoutSessions", decodeWorkoutSession)
        let setEntries = readArray(data, "setEntries", decodeSetEntry)
        let sleepEntries = readArray(data, "sleepEntries", decodeSleepEntry)
        let bodyWeightEntries = readArray(data, "bodyWeightEntries", decodeBodyWeightEntry)
        let hasEventList = data["scheduledEvents"] != nil
        let decodedEvents = readArray(data, "scheduledEvents", decodeScheduledEvent)
        // Backups from before 1.5.0 hold sheet-created weekly events in the
        // legacy 0-based weekday convention (CAL-1).
        let events: [ScheduledEvent]
        if WeekdayConventionMigration.isLegacyBackup(version: version) {
            let generated = Set(workoutTemplates.filter { $0.origin == .generated }.map(\.id))
                .union(mealTemplates.filter { $0.origin == .generated }.map(\.id))
            events = decodedEvents.map {
                WeekdayConventionMigration.migrated($0, generatedTemplateIds: generated) ?? $0
            }
        } else {
            events = decodedEvents
        }
        let hasOccurrenceList = data["eventOccurrences"] != nil
        let occurrences = readArray(data, "eventOccurrences", decodeEventOccurrence)
        let waterDays = readArray(data, "waterDays", decodeWaterDay)
        let fasts = readArray(data, "fastingSessions", decodeFastingSession)
        let bodyMeasurements = readArray(data, "bodyMeasurements", decodeBodyMeasurement)

        // --- write ---
        for f in foods { try await food.insertFood(f) }
        for m in meals { try await meal.insertMeal(m) }
        for mi in mealItems { try await meal.insertMealItem(mi) }
        for t in mealTemplates { try await mealTemplate.insertMealTemplate(t) }
        for i in mealTemplateItems { try await mealTemplate.insertMealTemplateItem(i) }
        for e in exercises { try await exercise.insertExercise(e) }
        for t in workoutTemplates { try await workoutTemplate.insertWorkoutTemplate(t) }
        for te in templateExercises { try await workoutTemplate.insertTemplateExercise(te) }
        for s in sessions { try await workoutSession.insertWorkoutSession(s) }
        for se in setEntries { try await workoutSession.insertSetEntry(se) }
        for s in sleepEntries { try await sleep.insertSleepEntry(s) }
        for b in bodyWeightEntries { try await bodyWeight.insertBodyWeightEntry(b) }

        // The calendar is replaced only when the backup actually carries one
        // (BAK-2: a pre-1.2.0 export used to wipe it). Events missing from the
        // backup are soft-deleted rather than hard-deleted, so tombstones and the
        // "previously deleted" count survive (SYNC-6).
        if hasEventList {
            let keep = Set(events.map(\.id))
            for existing in try await event.allScheduledEvents() where !keep.contains(existing.id) {
                try await event.deleteScheduledEvent(id: existing.id)
            }
            for e in events { try await event.insertScheduledEvent(e) }
        }

        // Per-day completions/skips. Same rule as events: replaced only when the
        // backup carries them (older exports have none and leave history alone).
        if let occurrence, hasOccurrenceList {
            let keep = Set(occurrences.map(\.id))
            for existing in try await occurrence.allEventOccurrences() where !keep.contains(existing.id) {
                try await occurrence.deleteEventOccurrence(eventId: existing.eventId, date: existing.date)
            }
            for o in occurrences { try await occurrence.upsertEventOccurrence(o) }
        }

        // Water: one record per day, so restoring a day replaces it; days the
        // backup doesn't have are left alone, like every other log.
        if let water {
            for w in waterDays { try await water.saveWaterDay(w) }
        }

        // Fasts and measurements: restored by id, the rest left alone. A measurement
        // keeps the photos its namesake already has here (the file never has any).
        if let fasting {
            for f in fasts { try await fasting.saveFastingSession(f) }
        }
        if let measurements {
            for var m in bodyMeasurements {
                m.photoIds = try await measurements.bodyMeasurement(byId: m.id)?.photoIds ?? []
                try await measurements.saveBodyMeasurement(m)
            }
        }

        if let p = decodedProfile { try await profile.saveProfile(p) }

        if let prefs, let prefDict = data["preferences"] as? [String: Any] {
            prefs.restoreAll(from: prefDict)
        }
    }

    // MARK: - Row counts (for round-trip verification)

    public struct RowCounts: Equatable, Sendable {
        public var foods: Int
        public var meals: Int
        public var mealItems: Int
        public var mealTemplates: Int
        public var mealTemplateItems: Int
        public var exercises: Int
        public var workoutTemplates: Int
        public var templateExercises: Int
        public var workoutSessions: Int
        public var setEntries: Int
        public var sleepEntries: Int
        public var bodyWeightEntries: Int
        public var scheduledEvents: Int
        public var eventOccurrences: Int
        public var hasProfile: Bool
        public var waterDays: Int = 0
        public var fastingSessions: Int = 0
        public var bodyMeasurements: Int = 0
    }

    public func rowCounts() async throws -> RowCounts {
        let allMeals = try await meal.allMeals()
        let allMealTemplates = try await mealTemplate.allMealTemplates()
        let allWorkoutTemplates = try await workoutTemplate.allWorkoutTemplates()
        let allSessions = try await workoutSession.allWorkoutSessions()

        var mealItemCount = 0
        for m in allMeals { mealItemCount += try await meal.mealItems(byMealId: m.id).count }
        var mtItemCount = 0
        for t in allMealTemplates { mtItemCount += try await mealTemplate.mealTemplateItems(byTemplateId: t.id).count }
        var teCount = 0
        for t in allWorkoutTemplates { teCount += try await workoutTemplate.templateExercises(byTemplateId: t.id).count }
        var setCount = 0
        for s in allSessions { setCount += try await workoutSession.setEntries(bySessionId: s.id).count }

        return RowCounts(
            foods: try await food.allFoods().count,
            meals: allMeals.count,
            mealItems: mealItemCount,
            mealTemplates: allMealTemplates.count,
            mealTemplateItems: mtItemCount,
            exercises: try await exercise.allExercises().count,
            workoutTemplates: allWorkoutTemplates.count,
            templateExercises: teCount,
            workoutSessions: allSessions.count,
            setEntries: setCount,
            sleepEntries: try await sleep.allSleepEntries().count,
            bodyWeightEntries: try await bodyWeight.allBodyWeightEntries().count,
            scheduledEvents: try await event.allScheduledEvents().count,
            eventOccurrences: try await occurrence?.allEventOccurrences().count ?? 0,
            hasProfile: try await profile.profile() != nil,
            waterDays: try await water?.allWaterDays().count ?? 0,
            fastingSessions: try await fasting?.allFastingSessions().count ?? 0,
            bodyMeasurements: try await measurements?.allBodyMeasurements().count ?? 0
        )
    }
}

// MARK: - Encode helpers

// Exports carry fractional seconds so a round trip doesn't truncate timestamps
// (BAK-6); older exports have none, so decoding accepts both.
private nonisolated(unsafe) let isoFractional: ISO8601DateFormatter = {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return f
}()
private nonisolated(unsafe) let isoPlain = ISO8601DateFormatter()

/// Flutter v1.4.0 backups wrote local times with no zone designator
/// ("2026-01-01T00:00:00.000000"), which ISO8601DateFormatter rejects (TS-3).
/// Read them as local time, which is what Dart's `toIso8601String()` meant.
private let zonelessFormatters: [DateFormatter] = [
    "yyyy-MM-dd'T'HH:mm:ss.SSSSSS", "yyyy-MM-dd'T'HH:mm:ss.SSS", "yyyy-MM-dd'T'HH:mm:ss",
].map { pattern in
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.calendar = Calendar(identifier: .gregorian)
    f.timeZone = .current
    f.dateFormat = pattern
    return f
}

private func isoString(_ d: Date) -> String { isoFractional.string(from: d) }

private func encode(_ f: FoodItem) -> [String: Any] {
    var d: [String: Any] = [
        "id": f.id, "name": f.name, "unit": f.unit,
        "kcalPerUnit": f.kcalPerUnit, "proteinPerUnit": f.proteinPerUnit,
        "carbsPerUnit": f.carbsPerUnit, "fatPerUnit": f.fatPerUnit,
        "isStarter": f.isStarter,
        "tags": f.tags.map(\.rawValue).sorted(),
        "category": f.category.rawValue,
        "createdAt": isoString(f.createdAt),
        "updatedAt": isoString(f.updatedAt),
    ]
    if let b = f.brand { d["brand"] = b }
    if let code = f.barcode { d["barcode"] = code }
    return d
}

private func encodeMeal(_ m: Meal) -> [String: Any] {
    var d: [String: Any] = [
        "id": m.id, "date": m.date, "name": m.name,
        "createdAt": isoString(m.createdAt),
        "updatedAt": isoString(m.updatedAt),
    ]
    if let n = m.note { d["note"] = n }
    if let l = m.loggedAt { d["loggedAt"] = isoString(l) }
    if let s = m.sourceEventId { d["sourceEventId"] = s }
    return d
}

private func encode(_ mi: MealItem) -> [String: Any] {
    var d: [String: Any] = [
        "id": mi.id, "mealId": mi.mealId, "foodId": mi.foodId,
        "amount": mi.amount, "kcal": mi.kcal, "protein": mi.protein,
        "carbs": mi.carbs, "fat": mi.fat]
    if let name = mi.quickName { d["quickName"] = name }
    return d
}

private func encodeMealTemplate(_ t: MealTemplate) -> [String: Any] {
    var d: [String: Any] = [
        "id": t.id, "name": t.name, "origin": t.origin.rawValue,
        "isFavorite": t.isFavorite,
        "createdAt": isoString(t.createdAt),
        "updatedAt": isoString(t.updatedAt),
    ]
    if let desc = t.description { d["description"] = desc }
    if let s = t.slot { d["slot"] = s.rawValue }
    return d
}

private func encode(_ i: MealTemplateItem) -> [String: Any] {
    ["id": i.id, "templateId": i.templateId, "foodId": i.foodId, "amount": i.amount]
}

private func encode(_ e: Exercise) -> [String: Any] {
    var d: [String: Any] = ["id": e.id, "name": e.name, "unit": e.unit]
    if let m = e.primaryMuscle { d["primaryMuscle"] = m }
    if let n = e.notes { d["notes"] = n }
    if !e.equipment.isEmpty { d["equipment"] = e.equipment.map(\.rawValue).sorted() }
    if !e.contraindicatedFor.isEmpty { d["contraindicatedFor"] = e.contraindicatedFor.map(\.rawValue).sorted() }
    if !e.rehabFor.isEmpty { d["rehabFor"] = e.rehabFor.map(\.rawValue).sorted() }
    if let p = e.movementPattern { d["movementPattern"] = p.rawValue }
    if let m = e.mechanic { d["mechanic"] = m.rawValue }
    if let l = e.loadClass { d["loadClass"] = l.rawValue }
    return d
}

private func encodeWorkoutTemplate(_ t: WorkoutTemplate) -> [String: Any] {
    var d: [String: Any] = ["id": t.id, "name": t.name, "origin": t.origin.rawValue,
                             "customRest": t.customRest, "isFavorite": t.isFavorite]
    if let n = t.notes { d["notes"] = n }
    if let k = t.kind { d["kind"] = k.rawValue }
    return d
}

private func encode(_ te: TemplateExercise) -> [String: Any] {
    var d: [String: Any] = [
        "id": te.id, "templateId": te.templateId, "exerciseId": te.exerciseId,
        "orderIndex": te.orderIndex, "defaultSets": te.defaultSets, "isRest": te.isRest,
    ]
    if let r = te.defaultReps { d["defaultReps"] = r }
    if let w = te.defaultWeight { d["defaultWeight"] = w }
    if let s = te.defaultRestSeconds { d["defaultRestSeconds"] = s }
    return d
}

private func encodeSession(_ s: WorkoutSession) -> [String: Any] {
    var d: [String: Any] = ["id": s.id, "startedAt": isoString(s.startedAt)]
    if let t = s.templateId { d["templateId"] = t }
    if let e = s.endedAt { d["endedAt"] = isoString(e) }
    if let n = s.note { d["note"] = n }
    if let s = s.sourceEventId { d["sourceEventId"] = s }
    return d
}

private func encode(_ se: SetEntry) -> [String: Any] {
    var d: [String: Any] = [
        "id": se.id, "sessionId": se.sessionId, "exerciseId": se.exerciseId,
        "orderIndex": se.orderIndex, "reps": se.reps,
    ]
    if let w = se.weight { d["weight"] = w }
    if let r = se.restSeconds { d["restSeconds"] = r }
    return d
}

private func encode(_ s: SleepEntry) -> [String: Any] {
    var d: [String: Any] = ["id": s.id, "startedAt": isoString(s.startedAt)]
    if let e = s.endedAt { d["endedAt"] = isoString(e) }
    if let q = s.quality { d["quality"] = q }
    if let n = s.note { d["note"] = n }
    if let s = s.sourceEventId { d["sourceEventId"] = s }
    return d
}

private func encode(_ b: BodyWeightEntry) -> [String: Any] {
    var d: [String: Any] = ["id": b.id, "recordedAt": isoString(b.recordedAt), "kg": b.kg]
    if let n = b.note { d["note"] = n }
    return d
}

private func encode(_ w: WaterDay) -> [String: Any] {
    [
        "year": w.date.year, "month": w.date.month, "day": w.date.day,
        "glasses": w.glasses, "glassMl": w.glassMl,
        "updatedAt": isoString(w.updatedAt),
    ]
}

private func encode(_ f: FastingSession) -> [String: Any] {
    var d: [String: Any] = [
        "id": f.id, "startedAt": isoString(f.startedAt), "targetMinutes": f.targetMinutes,
        "preset": f.preset.rawValue, "updatedAt": isoString(f.updatedAt),
    ]
    if let e = f.endedAt { d["endedAt"] = isoString(e) }
    return d
}

/// Photo ids are left out on purpose: progress photos stay on the device.
private func encode(_ m: BodyMeasurementEntry) -> [String: Any] {
    var d: [String: Any] = [
        "id": m.id, "recordedAt": isoString(m.recordedAt), "updatedAt": isoString(m.updatedAt),
    ]
    for site in BodyMeasurementSite.allCases {
        if let v = m.value(site) { d["\(site.rawValue)Cm"] = v }
    }
    if let n = m.note { d["note"] = n }
    return d
}

private func encode(_ e: ScheduledEvent) -> [String: Any] {
    var d: [String: Any] = [
        "id": e.id, "title": e.title, "type": e.type.rawValue,
        "scheduledAt": isoString(e.scheduledAt),
        "status": e.status.rawValue, "recurrenceType": e.recurrenceType.rawValue,
    ]
    if let desc = e.description { d["description"] = desc }
    if let c = e.completedAt { d["completedAt"] = isoString(c) }
    if !e.recurrenceDays.isEmpty { d["recurrenceDays"] = e.recurrenceDays }
    if let ci = e.customInterval { d["customInterval"] = ci }
    if let re = e.recurrenceEndDate { d["recurrenceEndDate"] = isoString(re) }
    if let t = e.templateId { d["templateId"] = t }
    return d
}

private func encode(_ o: EventOccurrence) -> [String: Any] {
    var d: [String: Any] = [
        "eventId": o.eventId, "year": o.date.year, "month": o.date.month, "day": o.date.day,
        "status": o.status.rawValue,
    ]
    if let l = o.linkedLogId { d["linkedLogId"] = l }
    return d
}

// MARK: - Decode helpers

private func readArray<T>(_ data: [String: Any], _ key: String, _ decode: ([String: Any]) -> T?) -> [T] {
    guard let list = data[key] as? [[String: Any]] else { return [] }
    return list.compactMap(decode)
}

private func date(_ d: [String: Any], _ key: String) -> Date? {
    (d[key] as? String).flatMap { s in
        isoFractional.date(from: s) ?? isoPlain.date(from: s)
            ?? zonelessFormatters.lazy.compactMap { $0.date(from: s) }.first
    }
}

/// JSONSerialization hands booleans back as NSNumber, so `as? Bool` also accepts
/// a stray 0/1; accept only real booleans, defaulting to false (BAK-6).
private func flag(_ d: [String: Any], _ key: String) -> Bool {
    guard let n = d[key] as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() else { return false }
    return n.boolValue
}

private func decodeFoodItem(_ d: [String: Any]) -> FoodItem? {
    guard let id = d["id"] as? String, let name = d["name"] as? String else { return nil }
    return FoodItem(
        id: id, name: name, brand: d["brand"] as? String,
        unit: d["unit"] as? String ?? "100g",
        kcalPerUnit: d["kcalPerUnit"] as? Double ?? 0,
        proteinPerUnit: d["proteinPerUnit"] as? Double ?? 0,
        carbsPerUnit: d["carbsPerUnit"] as? Double ?? 0,
        fatPerUnit: d["fatPerUnit"] as? Double ?? 0,
        isStarter: flag(d, "isStarter"),
        tags: Set((d["tags"] as? [String] ?? []).compactMap(FoodTag.init(rawValue:))),
        category: (d["category"] as? String).flatMap(FoodCategory.init(rawValue:)) ?? .other,
        createdAt: date(d, "createdAt") ?? .now,
        updatedAt: date(d, "updatedAt") ?? .now,
        barcode: d["barcode"] as? String
    )
}

private func decodeMeal(_ d: [String: Any]) -> Meal? {
    guard let id = d["id"] as? String else { return nil }
    return Meal(
        id: id, date: d["date"] as? Int ?? 0, name: d["name"] as? String ?? "",
        note: d["note"] as? String,
        createdAt: date(d, "createdAt") ?? .now,
        updatedAt: date(d, "updatedAt") ?? .now,
        loggedAt: date(d, "loggedAt"),
        sourceEventId: d["sourceEventId"] as? String
    )
}

private func decodeMealItem(_ d: [String: Any]) -> MealItem? {
    guard let id = d["id"] as? String else { return nil }
    return MealItem(
        id: id, mealId: d["mealId"] as? String ?? "",
        foodId: d["foodId"] as? String ?? "",
        amount: d["amount"] as? Double ?? 0,
        kcal: d["kcal"] as? Double ?? 0,
        protein: d["protein"] as? Double ?? 0,
        carbs: d["carbs"] as? Double ?? 0,
        fat: d["fat"] as? Double ?? 0,
        quickName: d["quickName"] as? String
    )
}

private func decodeMealTemplate(_ d: [String: Any]) -> MealTemplate? {
    guard let id = d["id"] as? String else { return nil }
    return MealTemplate(
        id: id, name: d["name"] as? String ?? "",
        description: d["description"] as? String,
        origin: (d["origin"] as? String).flatMap(TemplateOrigin.init(rawValue:)) ?? .user,
        isFavorite: flag(d, "isFavorite"),
        createdAt: date(d, "createdAt") ?? .now,
        updatedAt: date(d, "updatedAt") ?? .now,
        slot: (d["slot"] as? String).flatMap(MealSlot.init(rawValue:))
    )
}

private func decodeMealTemplateItem(_ d: [String: Any]) -> MealTemplateItem? {
    guard let id = d["id"] as? String else { return nil }
    return MealTemplateItem(
        id: id, templateId: d["templateId"] as? String ?? "",
        foodId: d["foodId"] as? String ?? "",
        amount: d["amount"] as? Double ?? 0
    )
}

private func decodeExercise(_ d: [String: Any]) -> Exercise? {
    guard let id = d["id"] as? String else { return nil }
    return Exercise(
        id: id, name: d["name"] as? String ?? "",
        primaryMuscle: d["primaryMuscle"] as? String,
        unit: d["unit"] as? String ?? "kg",
        notes: d["notes"] as? String,
        equipment: Set((d["equipment"] as? [String] ?? []).compactMap(Equipment.init(rawValue:))),
        contraindicatedFor: Set((d["contraindicatedFor"] as? [String] ?? []).compactMap(BodyPart.init(rawValue:))),
        rehabFor: Set((d["rehabFor"] as? [String] ?? []).compactMap(BodyPart.init(rawValue:))),
        movementPattern: (d["movementPattern"] as? String).flatMap(MovementPattern.init(rawValue:)),
        mechanic: (d["mechanic"] as? String).flatMap(Mechanic.init(rawValue:)),
        loadClass: (d["loadClass"] as? String).flatMap(LoadClass.init(rawValue:))
    )
}

private func decodeWorkoutTemplate(_ d: [String: Any]) -> WorkoutTemplate? {
    guard let id = d["id"] as? String else { return nil }
    return WorkoutTemplate(
        id: id, name: d["name"] as? String ?? "",
        notes: d["notes"] as? String,
        origin: (d["origin"] as? String).flatMap(TemplateOrigin.init(rawValue:)) ?? .user,
        customRest: flag(d, "customRest"),
        isFavorite: flag(d, "isFavorite"),
        kind: (d["kind"] as? String).flatMap(WorkoutTemplateKind.init(rawValue:))
    )
}

private func decodeTemplateExercise(_ d: [String: Any]) -> TemplateExercise? {
    guard let id = d["id"] as? String else { return nil }
    return TemplateExercise(
        id: id, templateId: d["templateId"] as? String ?? "",
        exerciseId: d["exerciseId"] as? String ?? "",
        orderIndex: d["orderIndex"] as? Int ?? 0,
        defaultSets: d["defaultSets"] as? Int ?? 3,
        defaultReps: d["defaultReps"] as? Int,
        defaultWeight: d["defaultWeight"] as? Double,
        defaultRestSeconds: d["defaultRestSeconds"] as? Int,
        isRest: flag(d, "isRest")
    )
}

private func decodeWorkoutSession(_ d: [String: Any]) -> WorkoutSession? {
    guard let id = d["id"] as? String else { return nil }
    return WorkoutSession(
        id: id, templateId: d["templateId"] as? String,
        startedAt: date(d, "startedAt") ?? .now,
        endedAt: date(d, "endedAt"),
        note: d["note"] as? String,
        sourceEventId: d["sourceEventId"] as? String
    )
}

private func decodeSetEntry(_ d: [String: Any]) -> SetEntry? {
    guard let id = d["id"] as? String else { return nil }
    return SetEntry(
        id: id, sessionId: d["sessionId"] as? String ?? "",
        exerciseId: d["exerciseId"] as? String ?? "",
        orderIndex: d["orderIndex"] as? Int ?? 0,
        reps: d["reps"] as? Int ?? 0,
        weight: d["weight"] as? Double,
        restSeconds: d["restSeconds"] as? Int
    )
}

private func decodeSleepEntry(_ d: [String: Any]) -> SleepEntry? {
    guard let id = d["id"] as? String else { return nil }
    return SleepEntry(
        id: id, startedAt: date(d, "startedAt") ?? .now,
        endedAt: date(d, "endedAt"),
        quality: d["quality"] as? Int,
        note: d["note"] as? String,
        sourceEventId: d["sourceEventId"] as? String
    )
}

private func decodeBodyWeightEntry(_ d: [String: Any]) -> BodyWeightEntry? {
    guard let id = d["id"] as? String else { return nil }
    return BodyWeightEntry(
        id: id, recordedAt: date(d, "recordedAt") ?? .now,
        kg: d["kg"] as? Double ?? 0,
        note: d["note"] as? String
    )
}

private func decodeScheduledEvent(_ d: [String: Any]) -> ScheduledEvent? {
    guard let id = d["id"] as? String else { return nil }
    return ScheduledEvent(
        id: id, title: d["title"] as? String ?? "",
        description: d["description"] as? String,
        type: (d["type"] as? String).flatMap(EventType.init(rawValue:)) ?? .meal,
        scheduledAt: date(d, "scheduledAt") ?? .now,
        completedAt: date(d, "completedAt"),
        status: (d["status"] as? String).flatMap(EventStatus.init(rawValue:)) ?? .planned,
        recurrenceType: (d["recurrenceType"] as? String).flatMap(RecurrenceType.init(rawValue:)) ?? .none,
        recurrenceDays: d["recurrenceDays"] as? [Int] ?? [],
        customInterval: d["customInterval"] as? Int,
        recurrenceEndDate: date(d, "recurrenceEndDate"),
        templateId: d["templateId"] as? String
    )
}

private func decodeEventOccurrence(_ d: [String: Any]) -> EventOccurrence? {
    guard let eventId = d["eventId"] as? String,
          let y = d["year"] as? Int, let m = d["month"] as? Int, let day = d["day"] as? Int
    else { return nil }
    return EventOccurrence(
        eventId: eventId, date: LocalDate(year: y, month: m, day: day),
        status: (d["status"] as? String).flatMap(OccurrenceStatus.init(rawValue:)) ?? .completed,
        linkedLogId: d["linkedLogId"] as? String
    )
}

private func decodeWaterDay(_ d: [String: Any]) -> WaterDay? {
    guard let y = d["year"] as? Int, let m = d["month"] as? Int, let day = d["day"] as? Int,
          let glasses = d["glasses"] as? Int
    else { return nil }
    return WaterDay(
        date: LocalDate(year: y, month: m, day: day), glasses: glasses,
        glassMl: d["glassMl"] as? Int ?? WaterDay.defaultGlassMl,
        updatedAt: date(d, "updatedAt") ?? .distantPast
    )
}

private func decodeFastingSession(_ d: [String: Any]) -> FastingSession? {
    guard let id = d["id"] as? String, let start = date(d, "startedAt"),
          let minutes = d["targetMinutes"] as? Int, minutes > 0
    else { return nil }
    return FastingSession(
        id: id, startedAt: start, targetMinutes: minutes,
        preset: (d["preset"] as? String).flatMap(FastingPreset.init(rawValue:)) ?? .custom,
        endedAt: date(d, "endedAt"),
        updatedAt: date(d, "updatedAt") ?? start
    )
}

private func decodeBodyMeasurement(_ d: [String: Any]) -> BodyMeasurementEntry? {
    guard let id = d["id"] as? String, let recorded = date(d, "recordedAt") else { return nil }
    var m = BodyMeasurementEntry(
        id: id, recordedAt: recorded, note: d["note"] as? String,
        updatedAt: date(d, "updatedAt") ?? recorded)
    for site in BodyMeasurementSite.allCases {
        m.set(site, (d["\(site.rawValue)Cm"] as? NSNumber)?.doubleValue)
    }
    return m.hasContent ? m : nil
}
