import Foundation
import Testing
@testable import WellnessUI

@Suite("RTL and completeness")
struct RTLAndCompletenessTests {

    private func loadCatalog() throws -> [String: Any] {
        let url = try #require(Bundle.module.url(forResource: "Localizable", withExtension: "xcstrings"))
        let data = try Data(contentsOf: url)
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        return json["strings"] as! [String: Any]
    }

    private func hebrewTranslations() throws -> [String: String] {
        let strings = try loadCatalog()
        var result: [String: String] = [:]
        for (key, value) in strings {
            guard let entry = value as? [String: Any],
                  let locs = entry["localizations"] as? [String: Any],
                  let he = locs["he"] as? [String: Any],
                  let unit = he["stringUnit"] as? [String: Any],
                  let text = unit["value"] as? String else { continue }
            result[key] = text
        }
        return result
    }

    @Test("Hebrew translations don't contain stray LTR markers")
    func noStrayLTRMarkers() throws {
        let translations = try hebrewTranslations()
        var issues: [String] = []

        for (key, value) in translations {
            if value.contains("\u{200E}") {
                issues.append("\(key): contains U+200E LTR mark")
            }
        }

        #expect(issues.isEmpty, "Hebrew translations with stray LTR markers: \(issues)")
    }

    @Test("Hebrew translations don't start with Latin characters (except format specifiers)")
    func noLatinLeading() throws {
        let translations = try hebrewTranslations()
        var issues: [String] = []

        for (key, value) in translations {
            guard !value.isEmpty else { continue }
            if key.contains("%") { continue }
            let first = value.first!
            if first.isASCII && first.isLetter {
                issues.append("\(key): starts with '\(first)' → \"\(value)\"")
            }
        }

        #expect(issues.count <= 5, "Hebrew translations starting with Latin chars: \(issues.prefix(20))")
    }

    @Test("Hebrew text doesn't contain obvious English words")
    func noObviousEnglish() throws {
        let translations = try hebrewTranslations()
        let englishWords = ["the ", "and ", "or ", "is ", "are ", "was ", "with ", "for ", "from "]
        var issues: [String] = []

        for (key, value) in translations {
            let lower = value.lowercased()
            for word in englishWords {
                if lower.contains(word) {
                    issues.append("\(key): contains \"\(word.trimmingCharacters(in: .whitespaces))\" → \"\(value)\"")
                }
            }
        }

        #expect(issues.isEmpty, "Hebrew translations containing English words: \(issues)")
    }

    @Test("All camelCase keys in xcstrings have Hebrew translations")
    func allCamelCaseKeysHaveHebrew() throws {
        let strings = try loadCatalog()
        var missingHebrew: [String] = []

        for (key, value) in strings {
            let isCamelCase = key.first?.isLowercase == true &&
                              key.contains(where: { $0.isUppercase }) &&
                              !key.contains(" ") && !key.contains("%")
            guard isCamelCase else { continue }

            guard let entry = value as? [String: Any],
                  let locs = entry["localizations"] as? [String: Any],
                  let he = locs["he"] as? [String: Any],
                  let unit = he["stringUnit"] as? [String: Any],
                  let text = unit["value"] as? String,
                  !text.isEmpty else {
                missingHebrew.append(key)
                continue
            }
        }

        #expect(missingHebrew.isEmpty, "camelCase keys without Hebrew: \(missingHebrew.sorted().prefix(20))")
    }

    @Test("Short Hebrew translations aren't suspiciously short vs English")
    func translationLengthRatio() throws {
        let strings = try loadCatalog()
        var suspicious: [String] = []

        for (key, value) in strings {
            guard let entry = value as? [String: Any],
                  let locs = entry["localizations"] as? [String: Any],
                  let en = locs["en"] as? [String: Any],
                  let enUnit = en["stringUnit"] as? [String: Any],
                  let enText = enUnit["value"] as? String,
                  let he = locs["he"] as? [String: Any],
                  let heUnit = he["stringUnit"] as? [String: Any],
                  let heText = heUnit["value"] as? String else { continue }

            if enText.count > 10 && heText.count == 1 && !key.contains("%") {
                suspicious.append("\(key): en=\"\(enText)\" → he=\"\(heText)\"")
            }
        }

        #expect(suspicious.isEmpty, "Suspiciously short Hebrew translations: \(suspicious)")
    }

    @Test("All error/warning messages have Hebrew translations")
    func errorMessagesHaveHebrew() throws {
        let translations = try hebrewTranslations()

        let errorKeys = [
            "somethingWentWrong", "tryAgain", "error",
            "errorSavingMeal", "errorSavingFood", "errorSavingTemplate",
            "errorSavingExercise", "errorUpdatingSleep",
            "fieldRequired", "fieldMustBeNumber",
            "fieldMustBePositive", "fieldMustBeNonNegative",
        ]

        for key in errorKeys {
            let he = translations[key]
            #expect(he != nil && !he!.isEmpty, "Missing Hebrew for error key: \(key)")
        }
    }

    @Test("All confirmation dialog keys have Hebrew")
    func confirmationDialogKeys() throws {
        let translations = try hebrewTranslations()

        let confirmKeys = [
            "areYouSure", "confirm", "thisActionCannotBeUndone",
            "deleteConfirmation", "deleteExerciseConfirmation",
            "deleteFoodConfirmation", "deleteTemplateConfirmation",
            "finishWorkoutConfirmation",
        ]

        for key in confirmKeys {
            let he = translations[key]
            #expect(he != nil && !he!.isEmpty, "Missing Hebrew for confirmation key: \(key)")
        }
    }

    @Test("Accessibility keys have Hebrew translations")
    func accessibilityKeysHaveHebrew() throws {
        let translations = try hebrewTranslations()

        let a11yKeys = [
            "a11yChartHeader", "a11yChartGoal", "a11yChartAverage",
            "a11yChartNoData", "a11yChartCoverage",
            "a11yGoalChart", "a11yGoalChartNoData",
            "a11yGoalStreakDays", "a11yGoalStreakDay", "a11yGoalAverage",
            "a11ySliderValue",
            "a11yTrendRising", "a11yTrendFalling", "a11yTrendFlat", "a11yTrendRoughlyFlat",
            "a11yPeriodDay", "a11yPeriodDays", "a11yPeriodWeek",
            "a11yPeriodWeeks", "a11yPeriodMonth", "a11yPeriodMonths",
        ]

        for key in a11yKeys {
            let he = translations[key]
            #expect(he != nil && !he!.isEmpty, "Missing Hebrew for a11y key: \(key)")
        }
    }

    @Test("Day and month names have Hebrew translations")
    func dayAndMonthNames() throws {
        let translations = try hebrewTranslations()

        let timeKeys = [
            "sunday", "monday",
            "mondayShort", "tuesdayShort", "wednesdayShort",
            "thursdayShort", "fridayShort", "saturdayShort", "sundayShort",
            "january", "february", "march", "april", "may", "june",
            "july", "august", "september", "october", "november", "december",
        ]

        for key in timeKeys {
            let he = translations[key]
            #expect(he != nil && !he!.isEmpty, "Missing Hebrew for time key: \(key)")
        }
    }

    @Test("All theme names have Hebrew translations")
    func themeNamesHaveHebrew() throws {
        let translations = try hebrewTranslations()

        let themeKeys = [
            "themeLavender", "themeSunset", "themeMidnight",
            "themeForest", "themeOcean", "themeCustom",
        ]

        for key in themeKeys {
            let he = translations[key]
            #expect(he != nil && !he!.isEmpty, "Missing Hebrew for theme key: \(key)")
        }
    }

    @Test("Muscle group names have Hebrew translations")
    func muscleGroupsHaveHebrew() throws {
        let translations = try hebrewTranslations()

        let muscleKeys = [
            "muscleChest", "muscleBack", "muscleShoulders",
            "muscleBiceps", "muscleTriceps", "muscleCore",
            "muscleQuadriceps", "muscleHamstrings", "muscleCalves",
            "muscleGlutes", "muscleCardio",
        ]

        for key in muscleKeys {
            let he = translations[key]
            #expect(he != nil && !he!.isEmpty, "Missing Hebrew for muscle key: \(key)")
        }
    }

    @Test("Diet type keys have Hebrew translations")
    func dietTypesHaveHebrew() throws {
        let translations = try hebrewTranslations()

        let dietKeys = [
            "onboardingDietOmnivore", "onboardingDietCarnivore",
            "onboardingDietHerbivore", "vegetarian", "vegan",
            "pescatarian", "keto", "paleo",
        ]

        for key in dietKeys {
            let he = translations[key]
            #expect(he != nil && !he!.isEmpty, "Missing Hebrew for diet key: \(key)")
        }
    }

    @Test("Equipment keys have Hebrew translations")
    func equipmentKeysHaveHebrew() throws {
        let translations = try hebrewTranslations()

        let equipKeys = [
            "onboardingEquipmentBarbell", "onboardingEquipmentDumbbells",
            "onboardingEquipmentKettlebells", "onboardingEquipmentMachines",
            "onboardingEquipmentBands", "onboardingEquipmentPullup",
            "onboardingEquipmentCable", "onboardingEquipmentNone",
        ]

        for key in equipKeys {
            let he = translations[key]
            #expect(he != nil && !he!.isEmpty, "Missing Hebrew for equipment key: \(key)")
        }
    }

    @Test("Injury area keys have Hebrew translations")
    func injuryAreasHaveHebrew() throws {
        let translations = try hebrewTranslations()

        let injuryKeys = [
            "onboardingInjuriesBack", "onboardingInjuriesKnee",
            "onboardingInjuriesShoulder", "onboardingInjuriesNeck",
            "onboardingInjuriesHip", "onboardingInjuriesElbow",
            "onboardingInjuriesAnkle", "onboardingInjuriesNone",
        ]

        for key in injuryKeys {
            let he = translations[key]
            #expect(he != nil && !he!.isEmpty, "Missing Hebrew for injury key: \(key)")
        }
    }
}
