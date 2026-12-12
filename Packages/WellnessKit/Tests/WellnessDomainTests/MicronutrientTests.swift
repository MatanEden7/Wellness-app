import Foundation
import Testing
import WellnessCatalog
import WellnessModels
@testable import WellnessDomain

@Suite("Vitamins & minerals")
struct MicronutrientTests {
    private func item(_ foodId: String, kcal: Double) -> MealItem {
        MealItem(id: UUID().uuidString, mealId: "m", foodId: foodId, amount: 1,
                 kcal: kcal, protein: 0, carbs: 0, fat: 0)
    }

    // MARK: Targets from the profile

    @Test("targets follow age and sex (DRI reference values)")
    func targetsByProfile() {
        let man = MicronutrientTargets.targets(ageYears: 30, sex: "male")
        let woman = MicronutrientTargets.targets(ageYears: 30, sex: "female")
        #expect(man[.iron]?.daily == 8 && woman[.iron]?.daily == 18)
        #expect(man[.vitaminC]?.daily == 90 && woman[.vitaminC]?.daily == 75)
        #expect(man[.magnesium]?.daily == 400 && woman[.magnesium]?.daily == 310)
        #expect(man[.calcium]?.upperLimit == 2500)

        // Iron need drops for women after 50; calcium rises; vitamin D rises at 71+.
        let olderWoman = MicronutrientTargets.targets(ageYears: 60, sex: "female")
        #expect(olderWoman[.iron]?.daily == 8)
        #expect(olderWoman[.calcium]?.daily == 1200)
        #expect(MicronutrientTargets.targets(ageYears: 75, sex: "male")[.vitaminD]?.daily == 20)

        // Teens: more calcium, and a lower zinc ceiling.
        let teen = MicronutrientTargets.targets(ageYears: 16, sex: "female")
        #expect(teen[.calcium]?.daily == 1300 && teen[.iron]?.daily == 15 && teen[.zinc]?.upperLimit == 34)
        #expect(MicronutrientTargets.targets(ageYears: 13, sex: "male")[.sodium]?.daily == 1800)
    }

    @Test("every nutrient has a positive target for every age and sex")
    func targetsAreComplete() {
        for age in [13, 16, 25, 40, 60, 80] {
            for sex in ["male", "female", "other"] {
                let t = MicronutrientTargets.targets(ageYears: age, sex: sex)
                for n in Micronutrient.allCases {
                    #expect((t[n]?.daily ?? 0) > 0, "\(n) \(age) \(sex)")
                    if let ul = t[n]?.upperLimit { #expect(ul > t[n]!.daily) }
                }
                #expect(t[.sodium]?.isCeiling == true)
            }
        }
    }

    @Test("'other' takes the higher need and the lower limit")
    func otherSex() {
        let t = MicronutrientTargets.targets(ageYears: 30, sex: "other")
        #expect(t[.iron]?.daily == 18)       // female value
        #expect(t[.zinc]?.daily == 11)       // male value
        #expect(t[.sodium]?.daily == 2300)
    }

    // MARK: Status

    @Test("status bands: low <80%, on track 80–99%, perfect 100–150%, above need, over the limit")
    func status() {
        let iron = MicronutrientTarget(daily: 18, upperLimit: 45)
        #expect(MicronutrientIntake.status(amount: 10, target: iron) == .low)
        #expect(MicronutrientIntake.status(amount: 14.4, target: iron) == .onTrack)   // exactly 80%
        #expect(MicronutrientIntake.status(amount: 17.9, target: iron) == .onTrack)
        #expect(MicronutrientIntake.status(amount: 18, target: iron) == .perfect)     // exactly 100%
        #expect(MicronutrientIntake.status(amount: 27, target: iron) == .perfect)     // exactly 150%
        #expect(MicronutrientIntake.status(amount: 30, target: iron) == .aboveNeed)   // above need, under limit
        #expect(MicronutrientIntake.status(amount: 50, target: iron) == .overLimit)
    }

    @Test("sodium is a ceiling: perfect at or under the ideal level, over above the ceiling")
    func sodiumStatus() {
        let sodium = MicronutrientTargets.targets(ageYears: 30, sex: "male")[.sodium]!
        #expect(sodium.idealCeiling == 1500)
        #expect(MicronutrientIntake.status(amount: 1400, target: sodium) == .perfect)
        #expect(MicronutrientIntake.status(amount: 2000, target: sodium) == .onTrack)
        #expect(MicronutrientIntake.status(amount: 3000, target: sodium) == .overLimit)
    }

    @Test("vitamin A: only preformed retinol counts toward the upper limit")
    func vitaminALimit() {
        let targets = MicronutrientTargets.targets(ageYears: 30, sex: "male")
        func food(_ name: String) -> StarterFood { Catalog.foods.first { $0.name == name }! }
        // 500 g of carrots and 400 g of sweet potato: ~7,000 µg RAE, all provitamin A.
        let veg = MicronutrientIntake.report(items: [
            item(food("Carrots").id, kcal: 41 * 5), item(food("Sweet Potato").id, kcal: 86 * 4),
        ], days: 1, targets: targets) { Catalog.micronutrients[$0] }
        let vegA = try! #require(veg.rows.first { $0.nutrient == .vitaminA })
        #expect(vegA.amount > 3000)
        #expect(vegA.amountTowardLimit == 0)
        #expect(vegA.status == .aboveNeed)          // plenty, and safe
        // 100 g of liver is nearly 5,000 µg of retinol: genuinely over the limit.
        let liver = MicronutrientIntake.report(items: [item(food("Beef Liver").id, kcal: 135)],
                                               days: 1, targets: targets) { Catalog.micronutrients[$0] }
        #expect(liver.rows.first { $0.nutrient == .vitaminA }?.status == .overLimit)
    }

    // MARK: Report

    @Test("report: per-kcal scaling, per-day average and coverage")
    func report() {
        let data: [String: FoodMicronutrients] = [
            "milk": FoodMicronutrients(per100: [.calcium: 120, .sodium: 47], kcalPer100: 50),
        ]
        let targets = MicronutrientTargets.targets(ageYears: 30, sex: "male")
        // 250 ml of milk = 125 kcal → 300 mg calcium. Plus a custom food with no data.
        let r = MicronutrientIntake.report(
            items: [item("milk", kcal: 125), item("my-custom-food", kcal: 375)],
            days: 1, targets: targets) { data[$0] }
        let calcium = try! #require(r.rows.first { $0.nutrient == .calcium })
        #expect(abs(calcium.amount - 300) < 0.001)
        #expect(calcium.status == .low)
        #expect(abs(r.coverage - 0.25) < 0.001)

        // Over two days the same intake is half per day.
        let two = MicronutrientIntake.report(items: [item("milk", kcal: 125)], days: 2, targets: targets) { data[$0] }
        #expect(abs((two.rows.first { $0.nutrient == .calcium }?.amount ?? 0) - 150) < 0.001)
        #expect(MicronutrientIntake.report(items: [], days: 1, targets: targets) { data[$0] }.isEmpty)

        // Only custom foods (or no data file at all): flagged as "no data", not as 14 deficiencies.
        let custom = MicronutrientIntake.report(items: [item("mine", kcal: 500)], days: 1, targets: targets) { _ in nil }
        #expect(custom.hasNoData && !custom.isEmpty)
        #expect(!r.hasNoData)
        #expect(r.itemsWithoutData == 1 && r.quickAddItems == 0)
    }

    @Test("quick adds count as calories with no vitamin data, and the report says how many")
    func quickAddsHaveNoData() {
        let data: [String: FoodMicronutrients] = [
            "milk": FoodMicronutrients(per100: [.calcium: 120], kcalPer100: 50),
            // Even if some data were keyed on the quick-add id, it must not be used.
            MealItem.quickAddFoodId: FoodMicronutrients(per100: [.calcium: 1000], kcalPer100: 50),
        ]
        let targets = MicronutrientTargets.targets(ageYears: 30, sex: "male")
        let quick = FoodNutritionMath.quickAddItem(id: "q", mealId: "m", name: "Falafel", kcal: 375)!
        let r = MicronutrientIntake.report(
            items: [item("milk", kcal: 125), quick, item("mine", kcal: 100)],
            days: 1, targets: targets) { data[$0] }
        #expect(r.itemsWithoutData == 2)
        #expect(r.quickAddItems == 1)
        #expect(abs(r.coverage - 125.0 / 600) < 0.001)
        #expect(abs((r.rows.first { $0.nutrient == .calcium }?.amount ?? 0) - 300) < 0.001)
    }

    // MARK: Catalog data

    @Test("values are traceable: most foods carry a USDA record id, the rest are marked estimates")
    func dataSources() {
        let all = Catalog.micronutrients.values
        let usda = all.filter(\.isReferenceData)
        #expect(Double(usda.count) / Double(all.count) >= 0.85)
        for m in all {
            if m.isReferenceData {
                let id = m.source.dropFirst("usda:".count).split(separator: "~").first.map(String.init) ?? ""
                #expect(Int(id) != nil, "bad USDA id in \(m.source)")
            } else {
                #expect(m.source == "estimate")
            }
        }
        // The staples people actually log are reference data, not estimates.
        for name in ["Chicken Breast", "Eggs", "Whole Milk", "Brown Rice", "Banana", "Spinach", "Almonds", "Olive Oil"] {
            let food = Catalog.foods.first { $0.name == name }!
            #expect(Catalog.micronutrients[food.id]?.isReferenceData == true, "\(name)")
        }
    }

    @Test("the report says how much of the intake rests on reference data")
    func referenceShare() {
        let data: [String: FoodMicronutrients] = [
            "lab": FoodMicronutrients(per100: [.calcium: 100], kcalPer100: 100, source: "usda:123"),
            "guess": FoodMicronutrients(per100: [.calcium: 100], kcalPer100: 100),
        ]
        let targets = MicronutrientTargets.targets(ageYears: 30, sex: "male")
        let r = MicronutrientIntake.report(items: [item("lab", kcal: 300), item("guess", kcal: 100)],
                                           days: 1, targets: targets) { data[$0] }
        #expect(abs(r.referenceShare - 0.75) < 0.001)
    }

    @Test("every catalog food has all 14 values, non-negative, with usable energy")
    func catalogDataShape() {
        #expect(Catalog.micronutrients.count == Catalog.foods.count)
        for food in Catalog.foods {
            let m = try! #require(Catalog.micronutrients[food.id], "no data for \(food.name)")
            #expect(m.per100.count == Micronutrient.allCases.count, "\(food.name)")
            #expect(m.per100.values.allSatisfy { $0 >= 0 && $0.isFinite }, "\(food.name)")
            if food.kcal > 0 { #expect(m.kcalPer100 > 0, "\(food.name) needs kcal per 100 g") }
        }
    }

    @Test("known foods land where food tables put them")
    func catalogSpotChecks() {
        func perServing(_ name: String, _ n: Micronutrient, kcal: Double) -> Double {
            let food = Catalog.foods.first { $0.name == name }!
            return Catalog.micronutrients[food.id]!.amount(of: n, forKcal: kcal)
        }
        #expect((250...350).contains(perServing("Whole Milk", .calcium, kcal: 0.61 * 250)))    // a glass
        #expect((0.3...0.6).contains(perServing("Eggs", .vitaminB12, kcal: 70)))               // one egg
        #expect((60...80).contains(perServing("Orange", .vitaminC, kcal: 62)))                 // one orange
        #expect((380...460).contains(perServing("Banana", .potassium, kcal: 105)))             // one banana
        #expect(perServing("Salmon", .vitaminD, kcal: 208) > 10)                                // 100 g
        #expect(perServing("Soy Sauce", .sodium, kcal: 8) > 700)                                // a tablespoon
        #expect(perServing("Water", .sodium, kcal: 0) == 0)
    }

    @Test("a sensible day of catalog food gets most nutrients on track, and fast food blows sodium")
    func plausibleDays() {
        func kcal(_ name: String, units: Double) -> MealItem {
            let food = Catalog.foods.first { $0.name == name }!
            return item(food.id, kcal: food.kcal * units)
        }
        let targets = MicronutrientTargets.targets(ageYears: 30, sex: "male")
        let good = MicronutrientIntake.report(items: [
            kcal("Oats", units: 0.6), kcal("Whole Milk", units: 300), kcal("Banana", units: 1),
            kcal("Chicken Breast", units: 1.5), kcal("Brown Rice", units: 2), kcal("Broccoli", units: 1.5),
            kcal("Salmon", units: 1.5), kcal("Sweet Potato", units: 2), kcal("Spinach", units: 1),
            kcal("Almonds", units: 0.3), kcal("Orange", units: 1), kcal("Greek Yogurt", units: 2),
        ], days: 1, targets: targets) { Catalog.micronutrients[$0] }
        #expect(good.coverage == 1)
        #expect(good.over.isEmpty, "over: \(good.over.map(\.nutrient))")
        #expect(good.low.count <= 3, "low: \(good.low.map(\.nutrient))")

        let fastFood = MicronutrientIntake.report(items: [
            kcal("Big Mac", units: 2), kcal("French Fries", units: 2), kcal("Instant Noodles", units: 1),
        ], days: 1, targets: targets) { Catalog.micronutrients[$0] }
        #expect(fastFood.over.map(\.nutrient) == [.sodium])
        #expect(fastFood.low.count >= 5)
    }

    @Test("top sources are real foods rich in the nutrient")
    func topSources() {
        let foods = Catalog.foods.map { $0.toFoodItem(language: .english) }
        func names(_ n: Micronutrient) -> [String] {
            MicronutrientIntake.topSources(of: n, among: foods, limit: 5) { Catalog.micronutrients[$0] }.map(\.name)
        }
        #expect(names(.vitaminD).contains("Salmon"))
        #expect(names(.vitaminB12).contains("Beef Liver") || names(.vitaminB12).contains("Sardines"))
        #expect(names(.vitaminC).contains("Bell Pepper"))
        #expect(!names(.potassium).contains("Coffee, Black"))
    }

    // MARK: Enum shape

    @Test("eight vitamins, six minerals", arguments: Micronutrient.Kind.allCases)
    func kindCounts(_ kind: Micronutrient.Kind) {
        let members = Micronutrient.allCases.filter { $0.kind == kind }
        #expect(members.count == (kind == .vitamin ? 8 : 6))
    }

    @Test("each nutrient is a vitamin or a mineral",
          arguments: [
            (Micronutrient.vitaminA, Micronutrient.Kind.vitamin), (.vitaminC, .vitamin), (.vitaminD, .vitamin),
            (.vitaminE, .vitamin), (.vitaminK, .vitamin), (.vitaminB6, .vitamin), (.vitaminB12, .vitamin),
            (.folate, .vitamin), (.calcium, .mineral), (.iron, .mineral), (.magnesium, .mineral),
            (.zinc, .mineral), (.potassium, .mineral), (.sodium, .mineral),
          ])
    func kindOfEach(nutrient: Micronutrient, kind: Micronutrient.Kind) {
        #expect(nutrient.kind == kind)
    }

    @Test("micrograms for A, D, K, B12 and folate; milligrams for the rest",
          arguments: Micronutrient.allCases)
    func unitOfEach(_ nutrient: Micronutrient) {
        let micrograms: Set<Micronutrient> = [.vitaminA, .vitaminD, .vitaminK, .vitaminB12, .folate]
        #expect(nutrient.unit == (micrograms.contains(nutrient) ? .mcg : .mg))
    }
}
