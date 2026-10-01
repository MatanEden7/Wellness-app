import Testing
import WellnessModels
@testable import WellnessDomain

/// The Dietary Reference Intakes, transcribed from the published tables (Health
/// Canada "Reference values for vitamins / elements", the joint US–Canada DRIs;
/// sodium and potassium are the 2019 revision). Checked 2026-10-01. If a goal in
/// `MicronutrientTargets` changes, it must change here too, with a source.
@Suite("DRI reference table")
struct MicronutrientReferenceTableTests {
    // age sample, then RDA/AI in this order:
    // A, C, D, E, K, B6, B12, folate, calcium, iron, magnesium, zinc, potassium, sodium ceiling (CDRR)
    private static let male: [(Int, [Double])] = [
        (13, [600, 45, 15, 11, 60, 1.0, 1.8, 300, 1300, 8, 240, 8, 2500, 1800]),
        (16, [900, 75, 15, 15, 75, 1.3, 2.4, 400, 1300, 11, 410, 11, 3000, 2300]),
        (25, [900, 90, 15, 15, 120, 1.3, 2.4, 400, 1000, 8, 400, 11, 3400, 2300]),
        (40, [900, 90, 15, 15, 120, 1.3, 2.4, 400, 1000, 8, 420, 11, 3400, 2300]),
        (60, [900, 90, 15, 15, 120, 1.7, 2.4, 400, 1000, 8, 420, 11, 3400, 2300]),
        (75, [900, 90, 20, 15, 120, 1.7, 2.4, 400, 1200, 8, 420, 11, 3400, 2300]),
    ]
    private static let female: [(Int, [Double])] = [
        (13, [600, 45, 15, 11, 60, 1.0, 1.8, 300, 1300, 8, 240, 8, 2300, 1800]),
        (16, [700, 65, 15, 15, 75, 1.2, 2.4, 400, 1300, 15, 360, 9, 2300, 2300]),
        (25, [700, 75, 15, 15, 90, 1.3, 2.4, 400, 1000, 18, 310, 8, 2600, 2300]),
        (40, [700, 75, 15, 15, 90, 1.3, 2.4, 400, 1000, 18, 320, 8, 2600, 2300]),
        (60, [700, 75, 15, 15, 90, 1.5, 2.4, 400, 1200, 8, 320, 8, 2600, 2300]),
        (75, [700, 75, 20, 15, 90, 1.5, 2.4, 400, 1200, 8, 320, 8, 2600, 2300]),
    ]
    private static let order: [Micronutrient] = [
        .vitaminA, .vitaminC, .vitaminD, .vitaminE, .vitaminK, .vitaminB6, .vitaminB12, .folate,
        .calcium, .iron, .magnesium, .zinc, .potassium, .sodium,
    ]

    @Test("recommended intakes match the published table for every age group and sex")
    func recommendedIntakes() {
        for (sex, table) in [("male", Self.male), ("female", Self.female)] {
            for (age, expected) in table {
                let t = MicronutrientTargets.targets(ageYears: age, sex: sex)
                for (nutrient, value) in zip(Self.order, expected) {
                    #expect(t[nutrient]?.daily == value, "\(sex) \(age) \(nutrient)")
                }
            }
        }
    }

    @Test("upper limits match the published table; food-exempt limits are absent")
    func upperLimits() {
        // age: A (preformed), C, D, B6, calcium, iron, zinc
        let limits: [(Int, [Double])] = [
            (13, [1700, 1200, 100, 60, 3000, 40, 23]),
            (16, [2800, 1800, 100, 80, 3000, 45, 34]),
            (25, [3000, 2000, 100, 100, 2500, 45, 40]),
            (60, [3000, 2000, 100, 100, 2000, 45, 40]),
        ]
        let limited: [Micronutrient] = [.vitaminA, .vitaminC, .vitaminD, .vitaminB6, .calcium, .iron, .zinc]
        for sex in ["male", "female"] {
            for (age, expected) in limits {
                let t = MicronutrientTargets.targets(ageYears: age, sex: sex)
                for (nutrient, value) in zip(limited, expected) {
                    #expect(t[nutrient]?.upperLimit == value, "\(sex) \(age) \(nutrient)")
                }
                // Vitamin E and folate limits apply to synthetic forms only, magnesium's to
                // pharmacological sources only; K, B12 and potassium have none. None of them
                // can be exceeded from food, so none is set.
                for nutrient in [Micronutrient.vitaminE, .folate, .magnesium, .vitaminK, .vitaminB12, .potassium] {
                    #expect(t[nutrient]?.upperLimit == nil, "\(nutrient)")
                }
                #expect(t[.sodium]?.idealCeiling == (age < 14 ? 1200 : 1500))   // Adequate Intake
            }
        }
    }
}
