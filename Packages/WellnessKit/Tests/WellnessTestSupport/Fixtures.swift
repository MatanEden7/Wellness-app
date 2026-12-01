import Foundation
import WellnessModels

/// Builders for model values. Every parameter has a default so a test states only what
/// matters to it. Dates default to `referenceNow`, never the wall clock (several model
/// initializers default to `.now`; these always pass an explicit date).
public enum Fixture {
    /// `referenceNow`'s day as a `Meal.date`.
    public static let referenceDay = dateInt(2026, 3, 10)

    public static func profile(
        sex: String = "male", ageYears: Int = 30, heightCm: Int = 180, weightKg: Double = 80,
        goal: String = "maintenance", activityLevel: String = "moderate",
        trainingDaysPerWeek: Int = 3, trainingExperience: String = "beginner",
        equipment: [String] = [], dietType: String = "omnivore", mealCountPerDay: String = "3",
        exclusions: [String] = [], injuries: [String] = [],
        energyUnit: String = "kcal", weightUnit: String = "g",
        bmr: Double = 1800, tdee: Double = 2400, calorieTarget: Double = 2400,
        proteinTargetG: Double = 160, fatTargetG: Double = 70, carbsTargetG: Double = 280
    ) -> UserProfile {
        UserProfile(
            sex: sex, ageYears: ageYears, heightCm: heightCm, weightKg: weightKg,
            goal: goal, activityLevel: activityLevel, trainingDaysPerWeek: trainingDaysPerWeek,
            trainingExperience: trainingExperience, equipment: equipment, dietType: dietType,
            mealCountPerDay: mealCountPerDay, exclusions: exclusions, injuries: injuries,
            energyUnit: energyUnit, weightUnit: weightUnit, bmr: bmr, tdee: tdee,
            calorieTarget: calorieTarget, proteinTargetG: proteinTargetG,
            fatTargetG: fatTargetG, carbsTargetG: carbsTargetG)
    }

    public static func food(
        id: String = "f1", name: String = "Rice", brand: String? = nil, unit: String = "100g",
        kcal: Double = 130, protein: Double = 3, carbs: Double = 28, fat: Double = 0.5,
        isStarter: Bool = false, tags: Set<FoodTag> = [], category: FoodCategory = .other,
        createdAt: Date = referenceNow, updatedAt: Date = referenceNow
    ) -> FoodItem {
        FoodItem(
            id: id, name: name, brand: brand, unit: unit,
            kcalPerUnit: kcal, proteinPerUnit: protein, carbsPerUnit: carbs, fatPerUnit: fat,
            isStarter: isStarter, tags: tags, category: category,
            createdAt: createdAt, updatedAt: updatedAt)
    }

    public static func mealItem(
        id: String = "mi1", mealId: String = "m1", foodId: String = "f1", amount: Double = 1,
        kcal: Double = 100, protein: Double = 10, carbs: Double = 10, fat: Double = 5
    ) -> MealItem {
        MealItem(
            id: id, mealId: mealId, foodId: foodId, amount: amount,
            kcal: kcal, protein: protein, carbs: carbs, fat: fat)
    }

    public static func meal(
        id: String = "m1", date: Int = referenceDay, name: String = "Lunch", note: String? = nil,
        createdAt: Date = referenceNow, updatedAt: Date = referenceNow, loggedAt: Date? = nil,
        sourceEventId: String? = nil, items: [MealItem] = []
    ) -> Meal {
        Meal(
            id: id, date: date, name: name, note: note, createdAt: createdAt,
            updatedAt: updatedAt, loggedAt: loggedAt, sourceEventId: sourceEventId, items: items)
    }

    public static func mealTemplateItem(
        id: String = "mti1", templateId: String = "mt1", foodId: String = "f1", amount: Double = 1
    ) -> MealTemplateItem {
        MealTemplateItem(id: id, templateId: templateId, foodId: foodId, amount: amount)
    }

    public static func mealTemplate(
        id: String = "mt1", name: String = "Oats", description: String? = nil,
        origin: TemplateOrigin = .user, isFavorite: Bool = false, slot: MealSlot? = nil,
        createdAt: Date = referenceNow, updatedAt: Date = referenceNow,
        items: [MealTemplateItem] = []
    ) -> MealTemplate {
        MealTemplate(
            id: id, name: name, description: description, origin: origin, isFavorite: isFavorite,
            createdAt: createdAt, updatedAt: updatedAt, items: items, slot: slot)
    }

    public static func exercise(
        id: String = "e1", name: String = "Squat", primaryMuscle: String? = nil,
        unit: String = "kg", notes: String? = nil, equipment: Set<Equipment> = [],
        contraindicatedFor: Set<BodyPart> = [], rehabFor: Set<BodyPart> = [],
        movementPattern: MovementPattern? = nil, mechanic: Mechanic? = nil,
        loadClass: LoadClass? = nil
    ) -> Exercise {
        Exercise(
            id: id, name: name, primaryMuscle: primaryMuscle, unit: unit, notes: notes,
            equipment: equipment, contraindicatedFor: contraindicatedFor, rehabFor: rehabFor,
            movementPattern: movementPattern, mechanic: mechanic, loadClass: loadClass)
    }

    public static func templateExercise(
        id: String = "te1", templateId: String = "wt1", exerciseId: String = "e1",
        orderIndex: Int = 0, sets: Int = 3, reps: Int? = nil, weight: Double? = nil,
        restSeconds: Int? = nil, isRest: Bool = false
    ) -> TemplateExercise {
        TemplateExercise(
            id: id, templateId: templateId, exerciseId: exerciseId, orderIndex: orderIndex,
            defaultSets: sets, defaultReps: reps, defaultWeight: weight,
            defaultRestSeconds: restSeconds, isRest: isRest)
    }

    public static func workoutTemplate(
        id: String = "wt1", name: String = "Push Day", notes: String? = nil,
        origin: TemplateOrigin = .user, customRest: Bool = false, isFavorite: Bool = false,
        exercises: [TemplateExercise] = [], kind: WorkoutTemplateKind? = nil
    ) -> WorkoutTemplate {
        WorkoutTemplate(
            id: id, name: name, notes: notes, origin: origin, customRest: customRest,
            isFavorite: isFavorite, exercises: exercises, kind: kind)
    }

    public static func setEntry(
        id: String = "se1", sessionId: String = "s1", exerciseId: String = "e1",
        orderIndex: Int = 0, reps: Int = 10, weight: Double? = nil, restSeconds: Int? = nil
    ) -> SetEntry {
        SetEntry(
            id: id, sessionId: sessionId, exerciseId: exerciseId, orderIndex: orderIndex,
            reps: reps, weight: weight, restSeconds: restSeconds)
    }

    public static func session(
        id: String = "s1", templateId: String? = nil, startedAt: Date = referenceNow,
        endedAt: Date? = nil, note: String? = nil, sourceEventId: String? = nil,
        sets: [SetEntry] = []
    ) -> WorkoutSession {
        WorkoutSession(
            id: id, templateId: templateId, startedAt: startedAt, endedAt: endedAt, note: note,
            sourceEventId: sourceEventId, sets: sets)
    }

    public static func sleep(
        id: String = "sl1", startedAt: Date = referenceNow, endedAt: Date? = nil,
        quality: Int? = nil, note: String? = nil, sourceEventId: String? = nil
    ) -> SleepEntry {
        SleepEntry(
            id: id, startedAt: startedAt, endedAt: endedAt, quality: quality, note: note,
            sourceEventId: sourceEventId)
    }

    public static func bodyWeight(
        id: String = "bw1", recordedAt: Date = referenceNow, kg: Double = 80, note: String? = nil
    ) -> BodyWeightEntry {
        BodyWeightEntry(id: id, recordedAt: recordedAt, kg: kg, note: note)
    }

    public static func event(
        id: String = "ev1", title: String = "Lunch", description: String? = nil,
        type: EventType = .meal, scheduledAt: Date = referenceNow, completedAt: Date? = nil,
        status: EventStatus = .planned, recurrence: RecurrenceType = .none,
        recurrenceDays: [Int] = [], customInterval: Int? = nil, recurrenceEndDate: Date? = nil,
        templateId: String? = nil
    ) -> ScheduledEvent {
        ScheduledEvent(
            id: id, title: title, description: description, type: type, scheduledAt: scheduledAt,
            completedAt: completedAt, status: status, recurrenceType: recurrence,
            recurrenceDays: recurrenceDays, customInterval: customInterval,
            recurrenceEndDate: recurrenceEndDate, templateId: templateId)
    }

    public static func occurrence(
        eventId: String = "ev1", date: LocalDate = LocalDate(year: 2026, month: 3, day: 10),
        status: OccurrenceStatus = .completed, linkedLogId: String? = nil
    ) -> EventOccurrence {
        EventOccurrence(eventId: eventId, date: date, status: status, linkedLogId: linkedLogId)
    }
}
