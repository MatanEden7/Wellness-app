import Foundation
import SwiftData
import WellnessModels

// The store's shape at schema 4.0.0 (water per day, as shipped before 5.0.0),
// frozen. SwiftData needs the old shape to open an old store and migrate it, so
// this file never changes: edit SwiftDataModels.swift (the current schema)
// instead, and add a stage in `WellnessMigrationPlan`.
//
// Copied from SwiftDataModels.swift as it stood at 4.0.0.

extension WellnessSchemaV4 {

    // MARK: - Food

    @Model final class SDFoodItem: SyncTracked {
        var uid: String = ""

        // Sync envelope — see SyncMetadata.swift. Defaults keep this a lightweight
        // (additive) SwiftData migration: existing stores upgrade without a mapping.
        var syncUpdatedAt: Date = Date.distantPast
        var syncDeletedAt: Date?
        var syncServerSeq: Int?
        var syncOriginValue: String = SyncOrigin.selfAuthored.rawValue
        var syncOwnerId: String?
        var name: String = ""
        var brand: String?
        var unit: String = ""
        var kcalPerUnit: Double = 0
        var proteinPerUnit: Double = 0
        var carbsPerUnit: Double = 0
        var fatPerUnit: Double = 0
        var isStarter: Bool = false
        var tagValues: [String] = []
        var categoryValue: String = ""
        var createdAt: Date = Date.distantPast
        var updatedAt: Date = Date.distantPast
        /// Product barcode (EAN/UPC digits), schema 3.0.0. Optional: most foods have none.
        var barcode: String?

        init(_ m: FoodItem) {
            uid = m.id; name = m.name; brand = m.brand; unit = m.unit
            kcalPerUnit = m.kcalPerUnit; proteinPerUnit = m.proteinPerUnit
            carbsPerUnit = m.carbsPerUnit; fatPerUnit = m.fatPerUnit
            isStarter = m.isStarter
            tagValues = m.tags.map(\.rawValue).sorted()
            categoryValue = m.category.rawValue
            createdAt = m.createdAt; updatedAt = m.updatedAt
            barcode = m.barcode
        }

        var asModel: FoodItem {
            FoodItem(
                id: uid, name: name, brand: brand, unit: unit,
                kcalPerUnit: kcalPerUnit, proteinPerUnit: proteinPerUnit,
                carbsPerUnit: carbsPerUnit, fatPerUnit: fatPerUnit,
                isStarter: isStarter,
                tags: Set(tagValues.compactMap(FoodTag.init(rawValue:))),
                category: FoodCategory(rawValue: categoryValue) ?? .other,
                createdAt: createdAt, updatedAt: updatedAt,
                barcode: barcode
            )
        }

        func apply(_ m: FoodItem) {
            uid = m.id; name = m.name; brand = m.brand; unit = m.unit
            kcalPerUnit = m.kcalPerUnit; proteinPerUnit = m.proteinPerUnit
            carbsPerUnit = m.carbsPerUnit; fatPerUnit = m.fatPerUnit
            isStarter = m.isStarter
            tagValues = m.tags.map(\.rawValue).sorted()
            categoryValue = m.category.rawValue
            createdAt = m.createdAt; updatedAt = m.updatedAt
            barcode = m.barcode
        }
    }

    // MARK: - Meals

    @Model final class SDMeal: SyncTracked {
        var uid: String = ""

        #Index<SDMeal>([\.date], [\.loggedAt])

        // Sync envelope — see SyncMetadata.swift. Defaults keep this a lightweight
        // (additive) SwiftData migration: existing stores upgrade without a mapping.
        var syncUpdatedAt: Date = Date.distantPast
        var syncDeletedAt: Date?
        var syncServerSeq: Int?
        var syncOriginValue: String = SyncOrigin.selfAuthored.rawValue
        var syncOwnerId: String?
        var date: Int = 0
        var name: String = ""
        var note: String?
        var createdAt: Date = Date.distantPast
        var updatedAt: Date = Date.distantPast
        var loggedAt: Date?
        var sourceEventId: String?

        init(_ m: Meal) {
            uid = m.id; date = m.date; name = m.name; note = m.note
            createdAt = m.createdAt; updatedAt = m.updatedAt
            loggedAt = m.loggedAt; sourceEventId = m.sourceEventId
        }

        func asModel(items: [MealItem]) -> Meal {
            Meal(id: uid, date: date, name: name, note: note,
                 createdAt: createdAt, updatedAt: updatedAt,
                 loggedAt: loggedAt, sourceEventId: sourceEventId, items: items)
        }

        func apply(_ m: Meal) {
            uid = m.id; date = m.date; name = m.name; note = m.note
            createdAt = m.createdAt; updatedAt = m.updatedAt
            loggedAt = m.loggedAt; sourceEventId = m.sourceEventId
        }

        /// Content-only update: preserves `createdAt` and `sourceEventId`, which a
        /// caller editing name/note/date/items has no business overwriting (DATA-3).
        /// `date`/`name`/`note`/`loggedAt` remain editable — a caller correcting when
        /// a meal was actually logged still goes through this.
        func applyEdit(_ m: Meal, now: Date) {
            date = m.date; name = m.name; note = m.note
            loggedAt = m.loggedAt
            updatedAt = now
        }
    }

    @Model final class SDMealItem: SyncTracked {
        var uid: String = ""

        #Index<SDMealItem>([\.mealId])

        // Sync envelope — see SyncMetadata.swift. Defaults keep this a lightweight
        // (additive) SwiftData migration: existing stores upgrade without a mapping.
        var syncUpdatedAt: Date = Date.distantPast
        var syncDeletedAt: Date?
        var syncServerSeq: Int?
        var syncOriginValue: String = SyncOrigin.selfAuthored.rawValue
        var syncOwnerId: String?
        var mealId: String = ""
        var foodId: String = ""
        var amount: Double = 0
        var kcal: Double = 0
        var protein: Double = 0
        var carbs: Double = 0
        var fat: Double = 0
        /// Name of a quick-add item (no food behind it), schema 3.0.0.
        var quickName: String?

        init(_ m: MealItem) {
            uid = m.id; mealId = m.mealId; foodId = m.foodId
            amount = m.amount; kcal = m.kcal; protein = m.protein
            carbs = m.carbs; fat = m.fat; quickName = m.quickName
        }

        var asModel: MealItem {
            MealItem(id: uid, mealId: mealId, foodId: foodId, amount: amount,
                     kcal: kcal, protein: protein, carbs: carbs, fat: fat,
                     quickName: quickName)
        }

        func apply(_ m: MealItem) {
            uid = m.id; mealId = m.mealId; foodId = m.foodId
            amount = m.amount; kcal = m.kcal; protein = m.protein
            carbs = m.carbs; fat = m.fat; quickName = m.quickName
        }
    }

    // MARK: - Meal Templates

    @Model final class SDMealTemplate: SyncTracked {
        var uid: String = ""

        // Sync envelope — see SyncMetadata.swift. Defaults keep this a lightweight
        // (additive) SwiftData migration: existing stores upgrade without a mapping.
        var syncUpdatedAt: Date = Date.distantPast
        var syncDeletedAt: Date?
        var syncServerSeq: Int?
        var syncOriginValue: String = SyncOrigin.selfAuthored.rawValue
        var syncOwnerId: String?
        var name: String = ""
        var descriptionText: String?
        var originValue: String = ""
        var isFavorite: Bool = false
        var slotValue: String?
        var createdAt: Date = Date.distantPast
        var updatedAt: Date = Date.distantPast

        init(_ m: MealTemplate) {
            uid = m.id; name = m.name; descriptionText = m.description
            originValue = m.origin.rawValue; isFavorite = m.isFavorite
            slotValue = m.slot?.rawValue
            createdAt = m.createdAt; updatedAt = m.updatedAt
        }

        func asModel(items: [MealTemplateItem]) -> MealTemplate {
            MealTemplate(id: uid, name: name, description: descriptionText,
                         origin: TemplateOrigin(rawValue: originValue) ?? .user,
                         isFavorite: isFavorite,
                         createdAt: createdAt, updatedAt: updatedAt, items: items,
                         slot: slotValue.flatMap(MealSlot.init(rawValue:)))
        }

        func apply(_ m: MealTemplate) {
            uid = m.id; name = m.name; descriptionText = m.description
            originValue = m.origin.rawValue; isFavorite = m.isFavorite
            slotValue = m.slot?.rawValue
            createdAt = m.createdAt; updatedAt = m.updatedAt
        }

        /// Content-only update: preserves `origin`, `isFavorite` and `createdAt`.
        /// Favorites change only through `setFavorite` (DATA-3).
        func applyEdit(_ m: MealTemplate, now: Date) {
            name = m.name; descriptionText = m.description
            updatedAt = now
        }
    }

    @Model final class SDMealTemplateItem: SyncTracked {
        var uid: String = ""

        #Index<SDMealTemplateItem>([\.templateId])

        // Sync envelope — see SyncMetadata.swift. Defaults keep this a lightweight
        // (additive) SwiftData migration: existing stores upgrade without a mapping.
        var syncUpdatedAt: Date = Date.distantPast
        var syncDeletedAt: Date?
        var syncServerSeq: Int?
        var syncOriginValue: String = SyncOrigin.selfAuthored.rawValue
        var syncOwnerId: String?
        var templateId: String = ""
        var foodId: String = ""
        var amount: Double = 0

        init(_ m: MealTemplateItem) {
            uid = m.id; templateId = m.templateId; foodId = m.foodId; amount = m.amount
        }

        var asModel: MealTemplateItem {
            MealTemplateItem(id: uid, templateId: templateId, foodId: foodId, amount: amount)
        }

        func apply(_ m: MealTemplateItem) {
            uid = m.id; templateId = m.templateId; foodId = m.foodId; amount = m.amount
        }
    }

    // MARK: - Exercises

    @Model final class SDExercise: SyncTracked {
        var uid: String = ""

        // Sync envelope — see SyncMetadata.swift. Defaults keep this a lightweight
        // (additive) SwiftData migration: existing stores upgrade without a mapping.
        var syncUpdatedAt: Date = Date.distantPast
        var syncDeletedAt: Date?
        var syncServerSeq: Int?
        var syncOriginValue: String = SyncOrigin.selfAuthored.rawValue
        var syncOwnerId: String?
        var name: String = ""
        var primaryMuscle: String?
        var unit: String = ""
        var notes: String?
        var equipmentValues: [String] = []
        var contraindicatedValues: [String] = []
        var rehabValues: [String] = []
        var movementPatternValue: String?
        var mechanicValue: String?
        var loadClassValue: String?

        init(_ m: Exercise) {
            uid = m.id; name = m.name; primaryMuscle = m.primaryMuscle
            unit = m.unit; notes = m.notes
            equipmentValues = m.equipment.map(\.rawValue).sorted()
            contraindicatedValues = m.contraindicatedFor.map(\.rawValue).sorted()
            rehabValues = m.rehabFor.map(\.rawValue).sorted()
            movementPatternValue = m.movementPattern?.rawValue
            mechanicValue = m.mechanic?.rawValue
            loadClassValue = m.loadClass?.rawValue
        }

        var asModel: Exercise {
            Exercise(
                id: uid, name: name, primaryMuscle: primaryMuscle, unit: unit, notes: notes,
                equipment: Set(equipmentValues.compactMap(Equipment.init(rawValue:))),
                contraindicatedFor: Set(contraindicatedValues.compactMap(BodyPart.init(rawValue:))),
                rehabFor: Set(rehabValues.compactMap(BodyPart.init(rawValue:))),
                movementPattern: movementPatternValue.flatMap(MovementPattern.init(rawValue:)),
                mechanic: mechanicValue.flatMap(Mechanic.init(rawValue:)),
                loadClass: loadClassValue.flatMap(LoadClass.init(rawValue:))
            )
        }

        func apply(_ m: Exercise) {
            uid = m.id; name = m.name; primaryMuscle = m.primaryMuscle
            unit = m.unit; notes = m.notes
            equipmentValues = m.equipment.map(\.rawValue).sorted()
            contraindicatedValues = m.contraindicatedFor.map(\.rawValue).sorted()
            rehabValues = m.rehabFor.map(\.rawValue).sorted()
            movementPatternValue = m.movementPattern?.rawValue
            mechanicValue = m.mechanic?.rawValue
            loadClassValue = m.loadClass?.rawValue
        }
    }

    // MARK: - Workout Templates

    @Model final class SDWorkoutTemplate: SyncTracked {
        var uid: String = ""

        // Sync envelope — see SyncMetadata.swift. Defaults keep this a lightweight
        // (additive) SwiftData migration: existing stores upgrade without a mapping.
        var syncUpdatedAt: Date = Date.distantPast
        var syncDeletedAt: Date?
        var syncServerSeq: Int?
        var syncOriginValue: String = SyncOrigin.selfAuthored.rawValue
        var syncOwnerId: String?
        var name: String = ""
        var notes: String?
        var originValue: String = ""
        var customRest: Bool = false
        var isFavorite: Bool = false
        var kindValue: String?

        init(_ m: WorkoutTemplate) {
            uid = m.id; name = m.name; notes = m.notes
            originValue = m.origin.rawValue; customRest = m.customRest
            isFavorite = m.isFavorite; kindValue = m.kind?.rawValue
        }

        func asModel(exercises: [TemplateExercise]) -> WorkoutTemplate {
            WorkoutTemplate(id: uid, name: name, notes: notes,
                            origin: TemplateOrigin(rawValue: originValue) ?? .user,
                            customRest: customRest, isFavorite: isFavorite,
                            exercises: exercises,
                            kind: kindValue.flatMap(WorkoutTemplateKind.init(rawValue:)))
        }

        func apply(_ m: WorkoutTemplate) {
            uid = m.id; name = m.name; notes = m.notes
            originValue = m.origin.rawValue; customRest = m.customRest
            isFavorite = m.isFavorite; kindValue = m.kind?.rawValue
        }

        /// Content-only update: preserves `origin`, `customRest` and `isFavorite`.
        /// Favorites change only through `setFavorite` (DATA-3).
        func applyEdit(_ m: WorkoutTemplate) {
            name = m.name; notes = m.notes
        }
    }

    @Model final class SDTemplateExercise: SyncTracked {
        var uid: String = ""

        #Index<SDTemplateExercise>([\.templateId])

        // Sync envelope — see SyncMetadata.swift. Defaults keep this a lightweight
        // (additive) SwiftData migration: existing stores upgrade without a mapping.
        var syncUpdatedAt: Date = Date.distantPast
        var syncDeletedAt: Date?
        var syncServerSeq: Int?
        var syncOriginValue: String = SyncOrigin.selfAuthored.rawValue
        var syncOwnerId: String?
        var templateId: String = ""
        var exerciseId: String = ""
        var orderIndex: Int = 0
        var defaultSets: Int = 0
        var defaultReps: Int?
        var defaultWeight: Double?
        var defaultRestSeconds: Int?
        var isRest: Bool = false

        init(_ m: TemplateExercise) {
            uid = m.id; templateId = m.templateId; exerciseId = m.exerciseId
            orderIndex = m.orderIndex; defaultSets = m.defaultSets
            defaultReps = m.defaultReps; defaultWeight = m.defaultWeight
            defaultRestSeconds = m.defaultRestSeconds; isRest = m.isRest
        }

        var asModel: TemplateExercise {
            TemplateExercise(id: uid, templateId: templateId, exerciseId: exerciseId,
                             orderIndex: orderIndex, defaultSets: defaultSets,
                             defaultReps: defaultReps, defaultWeight: defaultWeight,
                             defaultRestSeconds: defaultRestSeconds, isRest: isRest)
        }

        func apply(_ m: TemplateExercise) {
            uid = m.id; templateId = m.templateId; exerciseId = m.exerciseId
            orderIndex = m.orderIndex; defaultSets = m.defaultSets
            defaultReps = m.defaultReps; defaultWeight = m.defaultWeight
            defaultRestSeconds = m.defaultRestSeconds; isRest = m.isRest
        }
    }

    // MARK: - Workout Sessions

    @Model final class SDWorkoutSession: SyncTracked {
        var uid: String = ""

        // Sync envelope — see SyncMetadata.swift. Defaults keep this a lightweight
        // (additive) SwiftData migration: existing stores upgrade without a mapping.
        var syncUpdatedAt: Date = Date.distantPast
        var syncDeletedAt: Date?
        var syncServerSeq: Int?
        var syncOriginValue: String = SyncOrigin.selfAuthored.rawValue
        var syncOwnerId: String?
        var templateId: String?
        var startedAt: Date = Date.distantPast
        var endedAt: Date?
        var note: String?
        var sourceEventId: String?

        init(_ m: WorkoutSession) {
            uid = m.id; templateId = m.templateId; startedAt = m.startedAt
            endedAt = m.endedAt; note = m.note; sourceEventId = m.sourceEventId
        }

        func asModel(sets: [SetEntry]) -> WorkoutSession {
            WorkoutSession(id: uid, templateId: templateId, startedAt: startedAt,
                           endedAt: endedAt, note: note, sourceEventId: sourceEventId, sets: sets)
        }

        func apply(_ m: WorkoutSession) {
            uid = m.id; templateId = m.templateId; startedAt = m.startedAt
            endedAt = m.endedAt; note = m.note; sourceEventId = m.sourceEventId
        }
    }

    @Model final class SDSetEntry: SyncTracked {
        var uid: String = ""

        #Index<SDSetEntry>([\.sessionId])

        // Sync envelope — see SyncMetadata.swift. Defaults keep this a lightweight
        // (additive) SwiftData migration: existing stores upgrade without a mapping.
        var syncUpdatedAt: Date = Date.distantPast
        var syncDeletedAt: Date?
        var syncServerSeq: Int?
        var syncOriginValue: String = SyncOrigin.selfAuthored.rawValue
        var syncOwnerId: String?
        var sessionId: String = ""
        var exerciseId: String = ""
        var orderIndex: Int = 0
        var reps: Int = 0
        var weight: Double?
        var restSeconds: Int?

        init(_ m: SetEntry) {
            uid = m.id; sessionId = m.sessionId; exerciseId = m.exerciseId
            orderIndex = m.orderIndex; reps = m.reps
            weight = m.weight; restSeconds = m.restSeconds
        }

        var asModel: SetEntry {
            SetEntry(id: uid, sessionId: sessionId, exerciseId: exerciseId,
                     orderIndex: orderIndex, reps: reps,
                     weight: weight, restSeconds: restSeconds)
        }

        func apply(_ m: SetEntry) {
            uid = m.id; sessionId = m.sessionId; exerciseId = m.exerciseId
            orderIndex = m.orderIndex; reps = m.reps
            weight = m.weight; restSeconds = m.restSeconds
        }
    }

    // MARK: - Sleep

    @Model final class SDSleepEntry: SyncTracked {
        var uid: String = ""

        #Index<SDSleepEntry>([\.startedAt])

        // Sync envelope — see SyncMetadata.swift. Defaults keep this a lightweight
        // (additive) SwiftData migration: existing stores upgrade without a mapping.
        var syncUpdatedAt: Date = Date.distantPast
        var syncDeletedAt: Date?
        var syncServerSeq: Int?
        var syncOriginValue: String = SyncOrigin.selfAuthored.rawValue
        var syncOwnerId: String?
        var startedAt: Date = Date.distantPast
        var endedAt: Date?
        var quality: Int?
        var note: String?
        var sourceEventId: String?

        init(_ m: SleepEntry) {
            uid = m.id; startedAt = m.startedAt; endedAt = m.endedAt
            quality = m.quality; note = m.note; sourceEventId = m.sourceEventId
        }

        var asModel: SleepEntry {
            SleepEntry(id: uid, startedAt: startedAt, endedAt: endedAt,
                       quality: quality, note: note, sourceEventId: sourceEventId)
        }

        func apply(_ m: SleepEntry) {
            uid = m.id; startedAt = m.startedAt; endedAt = m.endedAt
            quality = m.quality; note = m.note; sourceEventId = m.sourceEventId
        }

        /// Content-only update: preserves `sourceEventId` (DATA-3).
        func applyEdit(_ m: SleepEntry) {
            startedAt = m.startedAt; endedAt = m.endedAt
            quality = m.quality; note = m.note
        }
    }

    // MARK: - Body Weight

    @Model final class SDBodyWeightEntry: SyncTracked {
        var uid: String = ""

        // Sync envelope — see SyncMetadata.swift. Defaults keep this a lightweight
        // (additive) SwiftData migration: existing stores upgrade without a mapping.
        var syncUpdatedAt: Date = Date.distantPast
        var syncDeletedAt: Date?
        var syncServerSeq: Int?
        var syncOriginValue: String = SyncOrigin.selfAuthored.rawValue
        var syncOwnerId: String?
        var recordedAt: Date = Date.distantPast
        var kg: Double = 0
        var note: String?

        init(_ m: BodyWeightEntry) {
            uid = m.id; recordedAt = m.recordedAt; kg = m.kg; note = m.note
        }

        var asModel: BodyWeightEntry {
            BodyWeightEntry(id: uid, recordedAt: recordedAt, kg: kg, note: note)
        }

        func apply(_ m: BodyWeightEntry) {
            uid = m.id; recordedAt = m.recordedAt; kg = m.kg; note = m.note
        }
    }

    // MARK: - Water (schema 4.0.0)

    /// One day of water (W3). `uid` is `WaterDay.key(date)`, so a day is one row.
    @Model final class SDWaterDay: SyncTracked {
        var uid: String = ""

        // Sync envelope — see SyncMetadata.swift.
        var syncUpdatedAt: Date = Date.distantPast
        var syncDeletedAt: Date?
        var syncServerSeq: Int?
        var syncOriginValue: String = SyncOrigin.selfAuthored.rawValue
        var syncOwnerId: String?
        /// `LocalDate.intValue` (yyyymmdd).
        var dateValue: Int = 0
        var glasses: Int = 0
        var glassMl: Int = 250
        var updatedAt: Date = Date.distantPast

        init(_ m: WaterDay) {
            uid = m.id; dateValue = m.date.intValue
            glasses = m.glasses; glassMl = m.glassMl; updatedAt = m.updatedAt
        }

        var asModel: WaterDay? {
            guard let date = LocalDate(intValue: dateValue) else { return nil }
            return WaterDay(date: date, glasses: glasses, glassMl: glassMl, updatedAt: updatedAt)
        }

        func apply(_ m: WaterDay) {
            uid = m.id; dateValue = m.date.intValue
            glasses = m.glasses; glassMl = m.glassMl; updatedAt = m.updatedAt
        }
    }

    // MARK: - Calendar

    @Model final class SDScheduledEvent: SyncTracked {
        var uid: String = ""

        // Sync envelope — see SyncMetadata.swift. Defaults keep this a lightweight
        // (additive) SwiftData migration: existing stores upgrade without a mapping.
        var syncUpdatedAt: Date = Date.distantPast
        var syncDeletedAt: Date?
        var syncServerSeq: Int?
        var syncOriginValue: String = SyncOrigin.selfAuthored.rawValue
        var syncOwnerId: String?
        var title: String = ""
        var descriptionText: String?
        var typeValue: String = ""
        var scheduledAt: Date = Date.distantPast
        var completedAt: Date?
        var statusValue: String = ""
        var recurrenceTypeValue: String = ""
        var recurrenceDays: [Int] = []
        var customInterval: Int?
        var recurrenceEndDate: Date?
        var templateId: String?

        init(_ m: ScheduledEvent) {
            uid = m.id; title = m.title; descriptionText = m.description
            typeValue = m.type.rawValue; scheduledAt = m.scheduledAt
            completedAt = m.completedAt; statusValue = m.status.rawValue
            recurrenceTypeValue = m.recurrenceType.rawValue
            recurrenceDays = m.recurrenceDays; customInterval = m.customInterval
            recurrenceEndDate = m.recurrenceEndDate; templateId = m.templateId
        }

        var asModel: ScheduledEvent {
            ScheduledEvent(
                id: uid, title: title, description: descriptionText,
                type: EventType(rawValue: typeValue) ?? .meal,
                scheduledAt: scheduledAt, completedAt: completedAt,
                status: EventStatus(rawValue: statusValue) ?? .planned,
                recurrenceType: RecurrenceType(rawValue: recurrenceTypeValue) ?? .none,
                recurrenceDays: recurrenceDays,
                customInterval: customInterval,
                recurrenceEndDate: recurrenceEndDate,
                templateId: templateId
            )
        }

        func apply(_ m: ScheduledEvent) {
            uid = m.id; title = m.title; descriptionText = m.description
            typeValue = m.type.rawValue; scheduledAt = m.scheduledAt
            completedAt = m.completedAt; statusValue = m.status.rawValue
            recurrenceTypeValue = m.recurrenceType.rawValue
            recurrenceDays = m.recurrenceDays; customInterval = m.customInterval
            recurrenceEndDate = m.recurrenceEndDate; templateId = m.templateId
        }
    }

    // MARK: - Event occurrence (per-occurrence state, keyed by eventId + LocalDate)

    @Model final class SDEventOccurrence: SyncTracked {
        /// `eventId|yyyy-MM-dd` — one row per (event, civil day).
        var uid: String = ""

        var syncUpdatedAt: Date = Date.distantPast
        var syncDeletedAt: Date?
        var syncServerSeq: Int?
        var syncOriginValue: String = SyncOrigin.selfAuthored.rawValue
        var syncOwnerId: String?
        var eventId: String = ""
        var year: Int = 1970
        var month: Int = 1
        var day: Int = 1
        var statusValue: String = OccurrenceStatus.completed.rawValue
        var linkedLogId: String?

        init(_ m: EventOccurrence) {
            uid = m.id; eventId = m.eventId
            year = m.date.year; month = m.date.month; day = m.date.day
            statusValue = m.status.rawValue; linkedLogId = m.linkedLogId
        }

        var asModel: EventOccurrence {
            EventOccurrence(
                eventId: eventId, date: LocalDate(year: year, month: month, day: day),
                status: OccurrenceStatus(rawValue: statusValue) ?? .completed,
                linkedLogId: linkedLogId
            )
        }

        func apply(_ m: EventOccurrence) {
            uid = m.id; eventId = m.eventId
            year = m.date.year; month = m.date.month; day = m.date.day
            statusValue = m.status.rawValue; linkedLogId = m.linkedLogId
        }
    }

    // MARK: - User Profile

    @Model final class SDUserProfile: SyncTracked {
        var key: String = "profile"

        // Sync envelope — see SyncMetadata.swift. Defaults keep this a lightweight
        // (additive) SwiftData migration: existing stores upgrade without a mapping.
        var syncUpdatedAt: Date = Date.distantPast
        var syncDeletedAt: Date?
        var syncServerSeq: Int?
        var syncOriginValue: String = SyncOrigin.selfAuthored.rawValue
        var syncOwnerId: String?
        var sex: String = ""
        var ageYears: Int = 0
        var heightCm: Int = 0
        var weightKg: Double = 0
        var goal: String = ""
        var activityLevel: String = ""
        var trainingDaysPerWeek: Int = 0
        var trainingExperience: String = ""
        var equipment: [String] = []
        var dietType: String = ""
        var mealCountPerDay: String = ""
        var exclusions: [String] = []
        var injuries: [String] = []
        var energyUnit: String = ""
        var weightUnit: String = ""
        var bmr: Double = 0
        var tdee: Double = 0
        var calorieTarget: Double = 0
        var proteinTargetG: Double = 0
        var fatTargetG: Double = 0
        var carbsTargetG: Double = 0

        init(_ m: UserProfile) {
            key = "profile"
            sex = m.sex; ageYears = m.ageYears; heightCm = m.heightCm
            weightKg = m.weightKg; goal = m.goal; activityLevel = m.activityLevel
            trainingDaysPerWeek = m.trainingDaysPerWeek
            trainingExperience = m.trainingExperience
            equipment = m.equipment; dietType = m.dietType
            mealCountPerDay = m.mealCountPerDay; exclusions = m.exclusions
            injuries = m.injuries; energyUnit = m.energyUnit; weightUnit = m.weightUnit
            bmr = m.bmr; tdee = m.tdee; calorieTarget = m.calorieTarget
            proteinTargetG = m.proteinTargetG; fatTargetG = m.fatTargetG
            carbsTargetG = m.carbsTargetG
        }

        var asModel: UserProfile {
            UserProfile(
                sex: sex, ageYears: ageYears, heightCm: heightCm, weightKg: weightKg,
                goal: goal, activityLevel: activityLevel,
                trainingDaysPerWeek: trainingDaysPerWeek,
                trainingExperience: trainingExperience,
                equipment: equipment, dietType: dietType,
                mealCountPerDay: mealCountPerDay, exclusions: exclusions,
                injuries: injuries, energyUnit: energyUnit, weightUnit: weightUnit,
                bmr: bmr, tdee: tdee, calorieTarget: calorieTarget,
                proteinTargetG: proteinTargetG, fatTargetG: fatTargetG,
                carbsTargetG: carbsTargetG
            )
        }

        func apply(_ m: UserProfile) {
            sex = m.sex; ageYears = m.ageYears; heightCm = m.heightCm
            weightKg = m.weightKg; goal = m.goal; activityLevel = m.activityLevel
            trainingDaysPerWeek = m.trainingDaysPerWeek
            trainingExperience = m.trainingExperience
            equipment = m.equipment; dietType = m.dietType
            mealCountPerDay = m.mealCountPerDay; exclusions = m.exclusions
            injuries = m.injuries; energyUnit = m.energyUnit; weightUnit = m.weightUnit
            bmr = m.bmr; tdee = m.tdee; calorieTarget = m.calorieTarget
            proteinTargetG = m.proteinTargetG; fatTargetG = m.fatTargetG
            carbsTargetG = m.carbsTargetG
        }
    }
}
