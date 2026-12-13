#if canImport(HealthKit)
import Foundation
import HealthKit
import WellnessModels

/// The real `HealthDataSource`. Everything the Apple Watch records lands in
/// HealthKit, so reading HealthKit is how the app sees the Watch.
public final class HealthKitSource: HealthDataSource, @unchecked Sendable {
    private let store = HKHealthStore()

    public init() {}

    public var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private static let readTypes: Set<HKObjectType> = [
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

    private static let baseWriteTypes: Set<HKSampleType> = [
        HKQuantityType(.bodyMass),
        HKCategoryType(.sleepAnalysis),
        HKObjectType.workoutType(),
    ]

    /// Dietary water joins the permission sheet only once water tracking ships (W3).
    private static var writeTypes: Set<HKSampleType> {
        ReleaseScope.showsWaterTracking
            ? baseWriteTypes.union([HKQuantityType(.dietaryWater)]) : baseWriteTypes
    }

    public func requestAuthorization() async throws {
        try await store.requestAuthorization(toShare: Self.writeTypes, read: Self.readTypes)
    }

    // MARK: - Reads

    public func daySummary(for day: Date) async throws -> HealthDaySummary {
        let cal = Calendar.current
        let start = cal.startOfDay(for: day)
        let end = cal.date(byAdding: .day, value: 1, to: start) ?? day
        async let steps = sum(.stepCount, unit: .count(), start, end)
        async let energy = sum(.activeEnergyBurned, unit: .kilocalorie(), start, end)
        async let exercise = sum(.appleExerciseTime, unit: .minute(), start, end)
        async let resting = latest(.restingHeartRate, unit: Self.bpm, start, end)
        async let heart = latest(.heartRate, unit: Self.bpm, start, end)
        return HealthDaySummary(
            steps: try await steps.map { Int($0.rounded()) },
            activeEnergyKcal: try await energy,
            exerciseMinutes: try await exercise,
            restingHeartRate: try await resting,
            latestHeartRate: try await heart)
    }

    public func workouts(from start: Date, to end: Date) async throws -> [HealthWorkout] {
        let samples = try await samples(HKObjectType.workoutType(), start, end)
        let me = HKSource.default().bundleIdentifier
        return samples.compactMap { $0 as? HKWorkout }.map { w in
            HealthWorkout(
                id: w.uuid.uuidString,
                activity: Self.activity(w.workoutActivityType),
                start: w.startDate, end: w.endDate,
                energyKcal: w.statistics(for: HKQuantityType(.activeEnergyBurned))?
                    .sumQuantity()?.doubleValue(for: .kilocalorie()),
                distanceKm: w.totalDistance?.doubleValue(for: .meterUnit(with: .kilo)),
                averageHeartRate: w.statistics(for: HKQuantityType(.heartRate))?
                    .averageQuantity()?.doubleValue(for: Self.bpm),
                sourceName: w.sourceRevision.source.name,
                isFromThisApp: w.sourceRevision.source.bundleIdentifier == me)
        }
    }

    public func sleepSamples(from start: Date, to end: Date) async throws -> [HealthSleepSample] {
        let asleep: Set<Int> = [
            HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
            HKCategoryValueSleepAnalysis.asleepCore.rawValue,
            HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
            HKCategoryValueSleepAnalysis.asleepREM.rawValue,
        ]
        let me = HKSource.default().bundleIdentifier
        return try await samples(HKCategoryType(.sleepAnalysis), start, end)
            .compactMap { $0 as? HKCategorySample }
            .filter { asleep.contains($0.value) }
            .map { HealthSleepSample(start: $0.startDate, end: $0.endDate,
                                     isFromThisApp: $0.sourceRevision.source.bundleIdentifier == me) }
    }

    public func weightSamples(from start: Date, to end: Date) async throws -> [HealthWeightSample] {
        let me = HKSource.default().bundleIdentifier
        return try await samples(HKQuantityType(.bodyMass), start, end)
            .compactMap { $0 as? HKQuantitySample }
            .map { HealthWeightSample(
                id: $0.uuid.uuidString, date: $0.startDate,
                kg: $0.quantity.doubleValue(for: .gramUnit(with: .kilo)),
                isFromThisApp: $0.sourceRevision.source.bundleIdentifier == me) }
    }

    /// Each value on its own: a refused type throws or reads empty and must not
    /// hide the others.
    public func bodyProfile() async throws -> HealthBodyProfile {
        var out = HealthBodyProfile()
        if let sex = try? store.biologicalSex().biologicalSex {
            switch sex {
            case .male: out.sex = "male"
            case .female: out.sex = "female"
            case .other: out.sex = "other"
            default: out.sex = nil
            }
        }
        out.dateOfBirth = try? store.dateOfBirthComponents()
        let now = Date()
        out.heightCm = try? await latest(.height, unit: .meterUnit(with: .centi), .distantPast, now)
        out.weightKg = try? await latest(.bodyMass, unit: .gramUnit(with: .kilo), .distantPast, now)
        return out
    }

    // MARK: - Writes

    public func saveWorkout(start: Date, end: Date) async throws {
        let config = HKWorkoutConfiguration()
        config.activityType = .traditionalStrengthTraining
        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: .local())
        try await builder.beginCollection(at: start)
        try await builder.endCollection(at: end)
        _ = try await builder.finishWorkout()
    }

    public func saveWeight(kg: Double, at date: Date) async throws {
        let sample = HKQuantitySample(
            type: HKQuantityType(.bodyMass),
            quantity: HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: kg),
            start: date, end: date)
        try await store.save(sample)
    }

    public func saveSleep(start: Date, end: Date) async throws {
        let sample = HKCategorySample(
            type: HKCategoryType(.sleepAnalysis),
            value: HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
            start: start, end: end)
        try await store.save(sample)
    }

    public func saveWater(ml: Double, at date: Date) async throws {
        let sample = HKQuantitySample(
            type: HKQuantityType(.dietaryWater),
            quantity: HKQuantity(unit: .literUnit(with: .milli), doubleValue: ml),
            start: date, end: date)
        try await store.save(sample)
    }

    public func removeLatestWater(from start: Date, to end: Date) async throws {
        let me = HKSource.default().bundleIdentifier
        guard let latest = try await samples(HKQuantityType(.dietaryWater), start, end)
            .first(where: { $0.sourceRevision.source.bundleIdentifier == me })
        else { return }
        try await store.delete(latest)
    }

    // MARK: - Helpers

    private static let bpm = HKUnit.count().unitDivided(by: .minute())

    private func samples(_ type: HKSampleType, _ start: Date, _ end: Date) async throws -> [HKSample] {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.sample(type: type, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)])
        return try await descriptor.result(for: store)
    }

    private func sum(_ id: HKQuantityTypeIdentifier, unit: HKUnit, _ start: Date, _ end: Date) async throws -> Double? {
        let type = HKQuantityType(id)
        let predicate = HKSamplePredicate.quantitySample(
            type: type, predicate: HKQuery.predicateForSamples(withStart: start, end: end))
        let descriptor = HKStatisticsQueryDescriptor(predicate: predicate, options: .cumulativeSum)
        return try await descriptor.result(for: store)?.sumQuantity()?.doubleValue(for: unit)
    }

    private func latest(_ id: HKQuantityTypeIdentifier, unit: HKUnit, _ start: Date, _ end: Date) async throws -> Double? {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(id),
                                         predicate: HKQuery.predicateForSamples(withStart: start, end: end))],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)],
            limit: 1)
        return try await descriptor.result(for: store).first?.quantity.doubleValue(for: unit)
    }

    private static func activity(_ type: HKWorkoutActivityType) -> HealthActivity {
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
}
#endif
