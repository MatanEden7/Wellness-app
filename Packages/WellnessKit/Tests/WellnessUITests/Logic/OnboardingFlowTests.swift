import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessUI

@Suite("Onboarding flow (O-1, O-2, O-4, O-6)")
struct OnboardingFlowTests {
    @Test("welcome first, goal before body, reminders last; language only when offered")
    func order() {
        let hebrewOnly = OnboardingStep.steps(fixedLanguage: .hebrew)
        #expect(hebrewOnly == [.welcome, .goal, .body, .equipment, .diet, .injuries, .summary, .reminders])
        #expect(OnboardingStep.steps(fixedLanguage: nil).first == .language)
        #expect(OnboardingStep.goal < OnboardingStep.body)
    }

    @Test("only equipment, diet and injuries can be skipped")
    func skippable() {
        #expect(OnboardingStep.allCases.filter(\.isSkippable) == [.equipment, .diet, .injuries])
    }

    @Test("skip defaults are a complete plan: bodyweight, everything, 3 meals, no injuries")
    func defaults() {
        #expect(OnboardingDefaults.equipment.isEmpty)
        #expect(OnboardingDefaults.dietType == "omnivore")
        #expect(OnboardingDefaults.mealCount == "3")
        #expect(OnboardingDefaults.exclusions.isEmpty)
        #expect(OnboardingDefaults.injuries.isEmpty)
    }
}

@Suite("Fill body details from Apple Health (O-3)")
struct OnboardingBodyTests {
    private let base = OnboardingBody(sex: "male", ageYears: 25, heightCm: 175, weightKg: 75)

    @Test func fillsEverythingHealthHas() {
        var body = base
        let filled = body.apply(HealthBodyProfile(
            sex: "female", dateOfBirth: DateComponents(year: 1990, month: 1, day: 1),
            heightCm: 164.6, weightKg: 58.26), now: referenceNow)
        #expect(filled == 4)
        #expect(body == OnboardingBody(sex: "female", ageYears: 36, heightCm: 165, weightKg: 58.3))
    }

    @Test("missing or out-of-range values keep the manual entry")
    func keepsManualEntry() {
        var body = base
        let filled = body.apply(HealthBodyProfile(
            sex: "unknown", dateOfBirth: DateComponents(year: 2020, month: 1, day: 1),
            heightCm: 30, weightKg: 900), now: referenceNow)
        #expect(filled == 0)
        #expect(body == base)
        #expect(body.apply(.empty, now: referenceNow) == 0)
    }
}

@Suite("Plan in plain words (O-5, O-7)")
struct OnboardingPlanTests {
    @Test func weekPlan() {
        let week = OnboardingWeekPlan(trainingDays: 3, sessionMinutes: 30, mealCount: "4")
        #expect(week.workoutWeekdays == [1, 3, 5])
        #expect(week.workoutsPerWeek == 3)
        #expect(week.mealsPerDay == 4)
        #expect(OnboardingWeekPlan(trainingDays: 2, sessionMinutes: 45, mealCount: "intermittent_fasting_16_8").mealsPerDay == nil)
    }

    private func event(_ id: String, _ type: EventType, hour: Int, status: EventStatus = .planned) -> ScheduledEvent {
        ScheduledEvent(id: id, title: id, type: type, scheduledAt: at(2026, 3, 10, hour), status: status)
    }

    @Test("a planned workout today wins, the earliest one first")
    func workoutFirst() {
        let events = [event("meal", .meal, hour: 8), event("late", .workout, hour: 19), event("early", .workout, hour: 7)]
        #expect(PlanFirstAction.choose(todayEvents: events) == .startWorkout(events[2]))
    }

    @Test("no workout today (or only done ones) → log the first meal")
    func mealOtherwise() {
        #expect(PlanFirstAction.choose(todayEvents: []) == .logFirstMeal)
        #expect(PlanFirstAction.choose(todayEvents: [event("m", .meal, hour: 8)]) == .logFirstMeal)
        #expect(PlanFirstAction.choose(todayEvents: [event("w", .workout, hour: 8, status: .completed)]) == .logFirstMeal)
    }
}

@Suite("Profile details edit (O-4 'change later')")
struct ProfileDetailsMergeTests {
    @Test("edits keep stored order and ids this build doesn't know")
    func merge() {
        #expect(ProfileDetailsMerge.equipment(["dumbbells", "future_sled"], edited: [.dumbbells, .bands])
                == ["dumbbells", "future_sled", Equipment.bands.profileId])
        #expect(ProfileDetailsMerge.equipment(["dumbbells"], edited: []) == [])
        #expect(ProfileDetailsMerge.ids(["nuts", "kiwi"], edited: ["gluten"]) == ["kiwi", "gluten"])
        let knee = BodyPart.allCases[0]
        #expect(ProfileDetailsMerge.injuries([], edited: [knee]) == [knee.profileId])
    }
}
