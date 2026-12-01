import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

@Suite("Exercise enums")
struct ExerciseEnumsTests {
    @Test func muscleGroupResolvesEnglishHebrewAndKeys() {
        #expect(MuscleGroup(legacy: "Chest") == .chest)
        #expect(MuscleGroup(legacy: "chest") == .chest)
        #expect(MuscleGroup(legacy: "חזה") == .chest)
        #expect(MuscleGroup(legacy: "abs") == .core)
        #expect(MuscleGroup(legacy: "ליבה") == .core)
        #expect(MuscleGroup(legacy: " Quadriceps ") == .quadriceps)
        #expect(MuscleGroup(legacy: "ארבע-ראשי") == .quadriceps)
        #expect(MuscleGroup(legacy: "nonsense") == nil)
        #expect(MuscleGroup.quadriceps.labelKey == "muscleQuadriceps")
        #expect(MuscleGroup.core.labelKey == "muscleCore")
    }

    @Test func exerciseUnitFoldsLegacySpellings() {
        #expect(ExerciseUnit(legacy: "kg") == .kg)
        #expect(ExerciseUnit(legacy: "lbs") == .kg)
        #expect(ExerciseUnit(legacy: "bw") == .bodyweight)
        #expect(ExerciseUnit(legacy: "bodyweight") == .bodyweight)
        #expect(ExerciseUnit(legacy: "band") == .band)
        #expect(ExerciseUnit(legacy: "min") == .minutes)
        #expect(ExerciseUnit(legacy: "furlongs") == nil)
        #expect(ExerciseUnit.kg.isLoaded && !ExerciseUnit.band.isLoaded)
    }
}
