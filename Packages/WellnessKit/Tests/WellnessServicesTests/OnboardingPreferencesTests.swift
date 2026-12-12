import Testing
import Foundation
import WellnessModels
import WellnessCatalog
import WellnessDomain
import WellnessTestSupport
@testable import WellnessServices

@Suite("Session length preference (W-1)")
struct SessionLengthPreferenceTests {
    @Test func defaultsToFortyFiveAndRejectsOtherValues() {
        let defaults = TestDefaults.make()
        let prefs = Preferences(defaults: defaults)
        #expect(prefs.sessionLengthMinutes == 45)
        prefs.sessionLengthMinutes = 30
        #expect(prefs.sessionLengthMinutes == 30)
        prefs.sessionLengthMinutes = 60
        #expect(prefs.sessionLengthMinutes == 60)
        prefs.sessionLengthMinutes = 20
        #expect(prefs.sessionLengthMinutes == 45)
        defaults.set(999, forKey: Preferences.sessionLengthMinutesKey)
        #expect(prefs.sessionLengthMinutes == 45)
    }

    @Test func survivesBackupAndDeleteEverything() {
        let source = Preferences(defaults: TestDefaults.make())
        source.sessionLengthMinutes = 30
        let target = Preferences(defaults: TestDefaults.make())
        target.restoreAll(from: source.encodeAll())
        #expect(target.sessionLengthMinutes == 30)
        target.removeAll()
        #expect(target.sessionLengthMinutes == 45)
    }

    @Test("regeneration builds templates for the stored length")
    func regenerationUsesStoredLength() async throws {
        func totalExercises(minutes: Int) async throws -> Int {
            let stores = try StoreBackend.swiftData.makeStores()
            for starter in Catalog.exercises {
                try await stores.exercises.insertExercise(starter.toExercise(language: .english))
            }
            for starter in Catalog.foods {
                try await stores.foods.insertFood(starter.toFoodItem(language: .english))
            }
            let profile = SetupEngine.createUserProfile(
                sex: "male", ageYears: 30, heightCm: 180, weightKg: 82,
                goal: "muscle_gain", activityLevel: "moderate",
                trainingDaysPerWeek: 3, trainingExperience: "intermediate",
                equipment: ["dumbbells", "barbell_rack", "machines", "cable"],
                dietType: "omnivore", mealCountPerDay: "3"
            )
            try await stores.profile.saveProfile(profile)
            let prefs = Preferences(defaults: TestDefaults.make())
            prefs.sessionLengthMinutes = minutes
            let regen = ContentRegenerationService(
                food: stores.foods, mealTemplate: stores.mealTemplates,
                workoutTemplate: stores.workoutTemplates, exercise: stores.exercises,
                preferences: prefs
            )
            _ = try await regen.regenerate(profile: profile, language: .english, now: referenceNow)
            var total = 0
            for t in try await stores.workoutTemplates.allWorkoutTemplates() {
                total += try await stores.workoutTemplates.templateExercises(byTemplateId: t.id).count
            }
            return total
        }
        let short = try await totalExercises(minutes: 30)
        let long = try await totalExercises(minutes: 60)
        #expect(short > 0)
        #expect(short < long)
    }
}

@Suite("Plan reveal flag (O-7)")
struct PlanRevealFlagTests {
    @Test func revealsOnlyOncePendingAndSetUp() {
        let defaults = TestDefaults.make()
        #expect(!SetupFlags.shouldRevealPlan(defaults))
        SetupFlags.setPlanRevealPending(true, defaults)
        #expect(SetupFlags.isPlanRevealPending(defaults))
        #expect(!SetupFlags.shouldRevealPlan(defaults), "no reveal before the plan exists")
        SetupFlags.markSetupComplete(defaults)
        #expect(SetupFlags.shouldRevealPlan(defaults))
        SetupFlags.setPlanRevealPending(false, defaults)
        #expect(!SetupFlags.shouldRevealPlan(defaults))
        #expect(defaults.object(forKey: SetupFlags.planRevealPendingKey) == nil)
    }

    @Test("existing users, already set up, never see it")
    func existingUsersSkip() {
        let defaults = TestDefaults.make()
        SetupFlags.markSetupComplete(defaults)
        #expect(!SetupFlags.shouldRevealPlan(defaults))
    }
}
