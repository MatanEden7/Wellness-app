#if canImport(HealthKit)
import Testing
import Foundation
import HealthKit
import WellnessModels
@testable import WellnessServices

@Suite("HealthKit mapping — the pure part of HealthKitSource")
struct HealthKitMappingTests {
    @Test("every workout type lands in its kind, anything else is other")
    func activities() {
        let cases: [(HKWorkoutActivityType, HealthActivity)] = [
            (.traditionalStrengthTraining, .strength), (.functionalStrengthTraining, .strength),
            (.coreTraining, .strength), (.running, .running), (.walking, .walking),
            (.hiking, .walking), (.cycling, .cycling), (.swimming, .swimming),
            (.highIntensityIntervalTraining, .hiit), (.crossTraining, .hiit), (.mixedCardio, .hiit),
            (.yoga, .yoga), (.pilates, .yoga), (.flexibility, .yoga), (.mindAndBody, .yoga),
            (.tennis, .other), (.dance, .other), (.other, .other),
        ]
        for (type, kind) in cases { #expect(HealthKitMapping.activity(type) == kind) }
    }

    @Test("only the asleep stages count as sleep; in bed and awake don't")
    func asleep() {
        for v in [HKCategoryValueSleepAnalysis.asleepUnspecified, .asleepCore, .asleepDeep, .asleepREM] {
            #expect(HealthKitMapping.isAsleep(v.rawValue))
        }
        #expect(!HealthKitMapping.isAsleep(HKCategoryValueSleepAnalysis.inBed.rawValue))
        #expect(!HealthKitMapping.isAsleep(HKCategoryValueSleepAnalysis.awake.rawValue))
        #expect(!HealthKitMapping.isAsleep(99))
    }

    @Test("sex maps to the stored strings; not set is nil")
    func sex() {
        #expect(HealthKitMapping.sex(.male) == "male")
        #expect(HealthKitMapping.sex(.female) == "female")
        #expect(HealthKitMapping.sex(.other) == "other")
        #expect(HealthKitMapping.sex(.notSet) == nil)
    }

    @Test("a day runs midnight to midnight, 23 and 25 hours across DST")
    func dayBounds() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try #require(TimeZone(identifier: "Asia/Jerusalem"))
        func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int) -> Date {
            cal.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
        }
        let plain = HealthKitMapping.dayBounds(at(2026, 6, 10, 15), calendar: cal)
        #expect(plain.start == at(2026, 6, 10, 0))
        #expect(plain.end.timeIntervalSince(plain.start) == 24 * 3600)
        // Israel springs forward on Friday 27 March 2026 and falls back on 25 October 2026.
        let spring = HealthKitMapping.dayBounds(at(2026, 3, 27, 12), calendar: cal)
        #expect(spring.end.timeIntervalSince(spring.start) == 23 * 3600)
        let autumn = HealthKitMapping.dayBounds(at(2026, 10, 25, 12), calendar: cal)
        #expect(autumn.end.timeIntervalSince(autumn.start) == 25 * 3600)
    }

    @Test("steps round to the nearest whole step; no data stays nil")
    func steps() {
        #expect(HealthKitMapping.steps(nil) == nil)
        #expect(HealthKitMapping.steps(1234.4) == 1234)
        #expect(HealthKitMapping.steps(1234.5) == 1235)
        #expect(HealthKitMapping.steps(0) == 0)
    }

    @Test("water joins the write types only when water tracking ships")
    func writeTypes() {
        let water = HKQuantityType(.dietaryWater)
        #expect(!HealthKitMapping.writeTypes(water: false).contains(water))
        #expect(HealthKitMapping.writeTypes(water: true).contains(water))
        #expect(HealthKitMapping.writeTypes(water: true).count == HealthKitMapping.baseWriteTypes.count + 1)
        #expect(HealthKitMapping.writeTypes() == HealthKitMapping.writeTypes(water: ReleaseScope.showsWaterTracking))
        #expect(HealthKitMapping.readTypes.contains(HKObjectType.workoutType()))
        #expect(HealthKitMapping.readTypes.count == 11)
    }
}
#endif
