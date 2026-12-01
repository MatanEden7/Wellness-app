import Testing
import Foundation
import WellnessModels
import WellnessCatalog
@testable import WellnessDomain
import WellnessTestSupport

private let cal = Calendar.wellnessGregorian

// CAL-1 companion, CAL-9, CAL-10: what the generated calendar looks like.

@Suite("Calendar schedule generator")
struct ScheduleGeneratorTests {
    private let profile = UserProfile(sex: "male", ageYears: 30, heightCm: 180, weightKg: 80,
                                      goal: "maintenance", activityLevel: "moderate", trainingDaysPerWeek: 3)

    private func build(includeSleep: Bool = true, meals: Int = 3) -> [ScheduledEvent] {
        var counter = 0
        let workouts = (0..<3).map { CalendarScheduleGenerator.WorkoutTemplateRef(id: "w\($0)", name: "W\($0)", origin: .generated) }
        let mealRefs = (0..<meals).map { CalendarScheduleGenerator.MealTemplateRef(id: "m\($0)", name: "M\($0)", origin: .generated) }
        return CalendarScheduleGenerator(profile: profile).buildSchedule(
            workoutTemplates: workouts, mealTemplates: mealRefs, now: at(2026, 3, 4, 10),
            includeSleep: includeSleep, makeId: { counter += 1; return "id\(counter)" }
        )
    }

    @Test("generated weekly workouts start on the weekday they claim")
    func workoutStartsOnItsWeekday() {
        for e in build().filter({ $0.type == .workout }) {
            #expect(e.recurrenceDays == [cal.component(.weekday, from: e.scheduledAt)])
            #expect(RecurrenceMatcher.occurs(e, on: LocalDate(e.scheduledAt)))
            #expect(RecurrenceMatcher.occurs(e, on: LocalDate(e.scheduledAt).adding(days: 7)))
            #expect(!RecurrenceMatcher.occurs(e, on: LocalDate(e.scheduledAt).adding(days: 8)))
        }
    }

    @Test("a regeneration rebuild can leave out the sleep event")
    func sleepOptional() {
        #expect(build().contains { $0.type == .sleep })
        #expect(!build(includeSleep: false).contains { $0.type == .sleep })
    }

    @Test("CAL-9: an exhausted template pool no longer wraps around to earlier templates")
    func noWraparound() {
        let meals = build(meals: 2).filter { $0.type == .meal }
        #expect(meals.count == 3)
        #expect(meals.map(\.templateId) == ["m0", "m1", nil])
    }
}

@Suite("Schedule generator: slots and physio")
struct SlotAndPhysioScheduleTests {
    private func profile(meals: String = "3", days: Int = 3) -> UserProfile {
        UserProfile(sex: "male", ageYears: 30, heightCm: 180, weightKg: 80, goal: "maintenance",
                    activityLevel: "moderate", trainingDaysPerWeek: days, mealCountPerDay: meals)
    }

    private func schedule(_ p: UserProfile, workouts: [CalendarScheduleGenerator.WorkoutTemplateRef] = [],
                          meals: [CalendarScheduleGenerator.MealTemplateRef] = []) -> [ScheduledEvent] {
        var n = 0
        return CalendarScheduleGenerator(profile: p, language: .english).buildSchedule(
            workoutTemplates: workouts, mealTemplates: meals, now: at(2026, 3, 4, 10),
            includeSleep: false, makeId: { n += 1; return "id\(n)" })
    }

    @Test("CAL-9: a skipped slot keeps its own title and later slots keep their templates")
    func skippedSlotDoesNotShift() {
        // The generator produced Breakfast and Dinner only (Lunch skipped).
        let refs = [
            CalendarScheduleGenerator.MealTemplateRef(id: "b", name: "Breakfast: oats", origin: .generated, slot: .breakfast),
            CalendarScheduleGenerator.MealTemplateRef(id: "d", name: "Dinner: fish", origin: .generated, slot: .dinner),
        ]
        let meals = schedule(profile(), meals: refs).filter { $0.type == .meal }
        #expect(meals.map(\.templateId) == ["b", nil, "d"])
        #expect(meals.map(\.title) == ["Breakfast: oats", "Lunch", "Dinner: fish"])
    }

    @Test("CAL-9: generated templates carry the slot the calendar looks up, incl. IF 16:8")
    func generatorAndCalendarAgreeOnSlots() {
        for count in ["2", "3", "4", "intermittent_fasting_16_8"] {
            let p = MealSlotPlan.entries(forMealCount: count)
            var profile = profile(meals: count)
            profile.calorieTarget = 2400; profile.proteinTargetG = 150; profile.carbsTargetG = 250; profile.fatTargetG = 70
            let foods = Catalog.foods.map { $0.toFoodItem(language: .english) }
            let names = Dictionary(uniqueKeysWithValues: Catalog.foods.map { ($0.id, $0.name) })
            var n = 0
            let generated = MealTemplateGenerator(profile: profile, language: .english)
                .generateTemplates(availableFoods: foods, catalogNameById: names, makeId: { n += 1; return "g\(n)" })
            #expect(generated.map(\.template.slot) == p.map { Optional($0.slot) })
            let refs = generated.map {
                CalendarScheduleGenerator.MealTemplateRef(id: $0.template.id, name: $0.template.name,
                                                          origin: .generated, slot: $0.template.slot)
            }
            let events = schedule(profile, meals: refs).filter { $0.type == .meal }
            #expect(events.count == p.count)
            for (event, entry) in zip(events, p) {
                let template = generated.first { $0.template.slot == entry.slot }?.template
                #expect(event.templateId == template?.id)
                #expect(event.title.hasPrefix(entry.slot.label(.english)))
                #expect(cal.component(.hour, from: event.scheduledAt) == entry.hour)
            }
        }
    }

    @Test("CAL-9: legacy templates without a slot still pair by position")
    func legacyPositional() {
        let refs = (0..<3).map { CalendarScheduleGenerator.MealTemplateRef(id: "m\($0)", name: "M\($0)", origin: .generated) }
        #expect(schedule(profile(), meals: refs).filter { $0.type == .meal }.map(\.templateId) == ["m0", "m1", "m2"])
    }

    @Test("CAL-10: physio templates are scheduled on non-training days, not in the training rotation")
    func physioOnRestDays() {
        let workouts = [
            CalendarScheduleGenerator.WorkoutTemplateRef(id: "a", name: "A", origin: .generated),
            CalendarScheduleGenerator.WorkoutTemplateRef(id: "b", name: "B", origin: .generated),
            CalendarScheduleGenerator.WorkoutTemplateRef(id: "p", name: "Physio", origin: .generated, kind: .physio),
        ]
        let events = schedule(profile(days: 3), workouts: workouts).filter { $0.type == .workout }
        let training = events.filter { $0.templateId != "p" }
        let physio = events.filter { $0.templateId == "p" }
        #expect(training.count == 3)                       // Sun, Tue, Thu: physio didn't take a slot
        #expect(training.map(\.templateId) == ["a", "b", "a"])
        #expect(!physio.isEmpty)
        let trainingDays = Set(training.flatMap(\.recurrenceDays))
        #expect(physio.allSatisfy { Set($0.recurrenceDays).isDisjoint(with: trainingDays) })
        #expect(physio.allSatisfy { $0.recurrenceType == .weekly && cal.component(.hour, from: $0.scheduledAt) == 18 })
    }

    @Test("CAL-10: with only physio templates there is still no training event, and a 7-day week still schedules them")
    func physioEdgeCases() {
        let only = [CalendarScheduleGenerator.WorkoutTemplateRef(id: "p", name: "P", origin: .generated, kind: .physio)]
        #expect(schedule(profile(days: 3), workouts: only).filter { $0.type == .workout }.allSatisfy { $0.templateId == "p" })
        let all = [
            CalendarScheduleGenerator.WorkoutTemplateRef(id: "a", name: "A", origin: .generated),
            CalendarScheduleGenerator.WorkoutTemplateRef(id: "p", name: "P", origin: .generated, kind: .physio),
        ]
        let events = schedule(profile(days: 7), workouts: all).filter { $0.type == .workout }
        #expect(events.filter { $0.templateId == "a" }.count == 7)
        #expect(events.contains { $0.templateId == "p" })
    }

    @Test("CAL-10: the workout generator tags injury templates as physio")
    func generatorTagsPhysio() {
        var p = profile(days: 3)
        p.injuries = ["knee"]
        p.equipment = ["dumbbells"]
        let exercises = Catalog.exercises.map { $0.toExercise(language: .english) }
        var n = 0
        let out = WorkoutTemplateGenerator(profile: p, language: .english)
            .generateTemplates(allExercises: exercises, makeId: { n += 1; return "w\(n)" })
        let physio = out.filter { $0.template.kind == .physio }
        #expect(!physio.isEmpty)
        #expect(out.filter { $0.template.kind != .physio }.count >= 3)
    }
}
