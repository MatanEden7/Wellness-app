#if canImport(HealthKit)
import Foundation
import HealthKit
import WellnessModels

/// The pure part of `HealthKitSource`: how HealthKit's values map to the app's, with no
/// store and no query, so it's tested on the Mac. `HealthKitSource` keeps the calls that
/// need a device (queries, saves, permission).
enum HealthKitMapping {
    /// A Watch / Health workout type, in the app's few kinds.
    static func activity(_ type: HKWorkoutActivityType) -> HealthActivity {
        switch type {
        case .traditionalStrengthTraining, .functionalStrengthTraining, .coreTraining: .strength
        case .running: .running
        case .walking, .hiking: .walking
        case .cycling: .cycling
        case .swimming: .swimming
        case .highIntensityIntervalTraining, .crossTraining, .mixedCardio: .hiit
        case .yoga, .pilates, .flexibility, .mindAndBody: .yoga
        default: .other
        }
    }

    /// The sleep-analysis values that count as asleep (not in bed, not awake).
    static let asleepValues: Set<Int> = [
        HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
        HKCategoryValueSleepAnalysis.asleepCore.rawValue,
        HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
        HKCategoryValueSleepAnalysis.asleepREM.rawValue,
    ]

    static func isAsleep(_ value: Int) -> Bool { asleepValues.contains(value) }

    /// The profile's stored sex, nil when Health doesn't say.
    static func sex(_ sex: HKBiologicalSex) -> String? {
        switch sex {
        case .male: "male"
        case .female: "female"
        case .other: "other"
        default: nil
        }
    }

    /// The day a summary covers: local midnight to the next midnight (23 or 25 hours on
    /// a DST day).
    static func dayBounds(_ day: Date, calendar: Calendar) -> (start: Date, end: Date) {
        let start = calendar.startOfDay(for: day)
        return (start, calendar.date(byAdding: .day, value: 1, to: start) ?? day)
    }

    /// Steps as a whole number.
    static func steps(_ sum: Double?) -> Int? { sum.map { Int($0.rounded()) } }

    static let readTypes: Set<HKObjectType> = [
        HKQuantityType(.stepCount),
        HKQuantityType(.activeEnergyBurned),
        HKQuantityType(.appleExerciseTime),
        HKQuantityType(.heartRate),
        HKQuantityType(.restingHeartRate),
        HKQuantityType(.bodyMass),
        HKQuantityType(.height),
        HKCharacteristicType(.biologicalSex),
        HKCharacteristicType(.dateOfBirth),
        HKCategoryType(.sleepAnalysis),
        HKObjectType.workoutType(),
    ]

    static let baseWriteTypes: Set<HKSampleType> = [
        HKQuantityType(.bodyMass),
        HKCategoryType(.sleepAnalysis),
        HKObjectType.workoutType(),
    ]

    /// Dietary water joins the permission sheet only once water tracking ships (W3).
    static func writeTypes(water: Bool = ReleaseScope.showsWaterTracking) -> Set<HKSampleType> {
        water ? baseWriteTypes.union([HKQuantityType(.dietaryWater)]) : baseWriteTypes
    }
}
#endif
