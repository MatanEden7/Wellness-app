import Foundation
import Testing
@testable import WellnessUI

@Suite("Screen localization coverage")
struct ScreenLocalizationTests {

    private let xcstringsURL: URL? = Bundle.module.url(
        forResource: "Localizable",
        withExtension: "xcstrings"
    )

    private func allKeys() throws -> Set<String> {
        let url = try #require(xcstringsURL)
        let data = try Data(contentsOf: url)
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        let strings = json["strings"] as! [String: Any]
        return Set(strings.keys)
    }

    private func hebrewValue(for key: String) throws -> String? {
        let url = try #require(xcstringsURL)
        let data = try Data(contentsOf: url)
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        let strings = json["strings"] as! [String: Any]
        guard let entry = strings[key] as? [String: Any],
              let locs = entry["localizations"] as? [String: Any],
              let he = locs["he"] as? [String: Any],
              let unit = he["stringUnit"] as? [String: Any],
              let value = unit["value"] as? String else { return nil }
        return value
    }

    // MARK: - Dashboard Keys

    @Test("Dashboard has all required localization keys")
    func dashboardKeys() throws {
        let keys = try allKeys()
        let required = [
            "dashboard", "todaysNutrition", "todaysSchedule",
            "sessions", "avgHours", "proteinShort", "carbsShort", "fatShort",
            "workoutInProgress", "resume", "sleepTrackingActive",
        ]
        for key in required {
            #expect(keys.contains(key), "Missing dashboard key: \(key)")
            let he = try hebrewValue(for: key)
            #expect(he != nil && !he!.isEmpty, "No Hebrew for dashboard key: \(key)")
        }
    }

    // MARK: - Meals Keys

    @Test("Meals screen has all required localization keys")
    func mealsKeys() throws {
        let keys = try allKeys()
        let required = [
            "meals", "date", "noMeals", "tapToLogMeal",
            "delete", "newMeal", "fromTemplate",
            "kcal", "protein", "carbs", "fat",
        ]
        for key in required {
            #expect(keys.contains(key), "Missing meals key: \(key)")
            let he = try hebrewValue(for: key)
            #expect(he != nil && !he!.isEmpty, "No Hebrew for meals key: \(key)")
        }
    }

    // MARK: - Workouts Keys

    @Test("Workouts screen has all required localization keys")
    func workoutsKeys() throws {
        let keys = try allKeys()
        let required = [
            "workouts", "activeSession", "templates", "recentSessions",
            "noTemplates", "completeOnboarding", "noSessionsYet",
            "delete", "edit", "quickWorkout", "newTemplate",
            "start", "inProgress", "resume", "generated",
        ]
        for key in required {
            #expect(keys.contains(key), "Missing workouts key: \(key)")
            let he = try hebrewValue(for: key)
            #expect(he != nil && !he!.isEmpty, "No Hebrew for workouts key: \(key)")
        }
    }

    // MARK: - Sleep Keys

    @Test("Sleep screen has all required localization keys")
    func sleepKeys() throws {
        let keys = try allKeys()
        let required = [
            "sleep", "lastNightLabel", "sleepAvgSevenNights",
            "startSleepTimer", "recent", "noSleepDataTitle",
            "sleepHistoryEmpty", "delete", "stop", "sleepingEllipsis",
        ]
        for key in required {
            #expect(keys.contains(key), "Missing sleep key: \(key)")
            let he = try hebrewValue(for: key)
            #expect(he != nil && !he!.isEmpty, "No Hebrew for sleep key: \(key)")
        }
    }

    // MARK: - Calendar Keys

    @Test("Calendar screen has all required localization keys")
    func calendarKeys() throws {
        let keys = try allKeys()
        let required = [
            "calendarTitle", "previousMonth", "nextMonth",
            "addMealsWorkoutsSleep",
        ]
        for key in required {
            #expect(keys.contains(key), "Missing calendar key: \(key)")
            let he = try hebrewValue(for: key)
            #expect(he != nil && !he!.isEmpty, "No Hebrew for calendar key: \(key)")
        }
    }

    // MARK: - Analytics Keys

    @Test("Analytics screen has all required localization keys")
    func analyticsKeys() throws {
        let keys = try allKeys()
        let required = [
            "analyticsTitle",
            "analyticsRangeWeek", "analyticsRangeMonth",
            "analyticsRangeSixMonths", "analyticsRangeYear",
            "nutrition", "training", "sleep", "analyticsBodyWeight",
            "analyticsAvgKcal", "analyticsAvgProtein",
            "analyticsAvgCarbs", "analyticsAvgFat",
            "analyticsSessions", "analyticsTotalSets",
            "analyticsAvgHours", "analyticsAvgQuality",
            "analyticsLatest",
            "noMealData", "noWorkoutData", "noSleepData", "noWeightData",
        ]
        for key in required {
            #expect(keys.contains(key), "Missing analytics key: \(key)")
            let he = try hebrewValue(for: key)
            #expect(he != nil && !he!.isEmpty, "No Hebrew for analytics key: \(key)")
        }
    }

    // MARK: - Settings Keys

    @Test("Settings screen has all required localization keys")
    func settingsKeys() throws {
        let keys = try allKeys()
        let required = [
            "settings", "profile", "notifications",
            "appearance", "language", "backup", "about",
        ]
        for key in required {
            #expect(keys.contains(key), "Missing settings key: \(key)")
            let he = try hebrewValue(for: key)
            #expect(he != nil && !he!.isEmpty, "No Hebrew for settings key: \(key)")
        }
    }

    // MARK: - Profile Settings Keys

    @Test("Profile settings has all required localization keys")
    func profileSettingsKeys() throws {
        let keys = try allKeys()
        let required = [
            "profile", "physical", "goalsAndTraining",
            "age", "height", "heightUnit", "weight",
            "trainingDaysPerWeek", "experience",
            "onboardingSex", "onboardingMale", "onboardingFemale",
            "onboardingGoalLabel", "onboardingGoalFatLoss",
            "onboardingGoalMuscleBuild", "onboardingGoalMaintenance",
            "activity", "diet", "onboardingDietType",
            "beginner", "intermediate", "advanced",
        ]
        for key in required {
            #expect(keys.contains(key), "Missing profile key: \(key)")
            let he = try hebrewValue(for: key)
            #expect(he != nil && !he!.isEmpty, "No Hebrew for profile key: \(key)")
        }
    }

    // MARK: - Onboarding Keys

    @Test("Onboarding has all required localization keys")
    func onboardingKeys() throws {
        let keys = try allKeys()
        let required = [
            "onboardingWelcome", "welcome",
            "chooseLanguage", "next", "onboardingContinue",
            "aboutYou", "yourGoal", "onboardingActivityLevel",
            "onboardingActivitySedentary", "onboardingActivityLight",
            "onboardingActivityModerate", "onboardingActivityActive",
            "onboardingActivityVeryActive",
        ]
        for key in required {
            #expect(keys.contains(key), "Missing onboarding key: \(key)")
            let he = try hebrewValue(for: key)
            #expect(he != nil && !he!.isEmpty, "No Hebrew for onboarding key: \(key)")
        }
    }

    // MARK: - Meal Editor Keys

    @Test("Meal editor has all required localization keys")
    func mealEditorKeys() throws {
        let keys = try allKeys()
        let required = [
            "newMeal", "editMeal", "mealName", "save", "cancel",
            "addFood", "nutritionTotals", "unknownFood",
        ]
        for key in required {
            #expect(keys.contains(key), "Missing meal editor key: \(key)")
            let he = try hebrewValue(for: key)
            #expect(he != nil && !he!.isEmpty, "No Hebrew for meal editor key: \(key)")
        }
    }

    // MARK: - Workout Template Editor Keys

    @Test("Workout template editor has all required localization keys")
    func workoutTemplateEditorKeys() throws {
        let keys = try allKeys()
        let required = [
            "newTemplate", "editTemplate", "templateName",
            "notesOptional", "exercises", "templateNoExercisesAdded",
            "addExercise", "save", "sets", "reps", "weight",
            "restSeconds", "defaults", "add", "cancel",
            "searchExercises", "unknownExercise",
        ]
        for key in required {
            #expect(keys.contains(key), "Missing template editor key: \(key)")
            let he = try hebrewValue(for: key)
            #expect(he != nil && !he!.isEmpty, "No Hebrew for template editor key: \(key)")
        }
    }

    // MARK: - Sleep Sheet Keys

    @Test("Add sleep sheet has all required localization keys")
    func addSleepSheetKeys() throws {
        let keys = try allKeys()
        let required = [
            "logSleep", "editSleep", "save", "cancel",
            "sleepStartTime", "sleepDuration",
            "sleepQualityOptional", "howDidYouSleep",
        ]
        for key in required {
            #expect(keys.contains(key), "Missing sleep sheet key: \(key)")
            let he = try hebrewValue(for: key)
            #expect(he != nil && !he!.isEmpty, "No Hebrew for sleep sheet key: \(key)")
        }
    }

    // MARK: - Event Scheduling Keys

    @Test("Event scheduling sheet has all required localization keys")
    func eventSchedulingKeys() throws {
        let keys = try allKeys()
        let required = [
            "newEvent", "editEvent", "eventTitle", "eventType",
            "dateAndTime", "save", "cancel",
        ]
        for key in required {
            #expect(keys.contains(key), "Missing event scheduling key: \(key)")
            let he = try hebrewValue(for: key)
            #expect(he != nil && !he!.isEmpty, "No Hebrew for event scheduling key: \(key)")
        }
    }

    // MARK: - Food Editor Keys

    @Test("Food editor has all required localization keys")
    func foodEditorKeys() throws {
        let keys = try allKeys()
        let required = [
            "newFood", "editFood", "foodName", "save", "cancel",
            "calories", "protein", "carbs", "fat",
        ]
        for key in required {
            #expect(keys.contains(key), "Missing food editor key: \(key)")
            let he = try hebrewValue(for: key)
            #expect(he != nil && !he!.isEmpty, "No Hebrew for food editor key: \(key)")
        }
    }

    // MARK: - Format String Keys

    @Test("All format strings have Hebrew translations")
    func formatStringKeys() throws {
        let keys = try allKeys()
        let required = [
            "%lld exercises", "%lld done", "%lld planned",
            "%lld sets", "%lld min",
            "Since %@", "Started %@", "Set %lld",
            "× %lld reps", "of %lld kcal",
            "Nutrition per %@",
        ]
        for key in required {
            #expect(keys.contains(key), "Missing format key: \(key)")
            let he = try hebrewValue(for: key)
            #expect(he != nil && !he!.isEmpty, "No Hebrew for format key: \(key)")
        }
    }

    // MARK: - Tab Bar Keys

    @Test("Tab bar has all required localization keys")
    func tabBarKeys() throws {
        let keys = try allKeys()
        let required = [
            "dashboardTab", "mealsTab", "workoutsTab",
            "sleepTab", "calendarTooltip",
        ]
        for key in required {
            #expect(keys.contains(key), "Missing tab key: \(key)")
            let he = try hebrewValue(for: key)
            #expect(he != nil && !he!.isEmpty, "No Hebrew for tab key: \(key)")
        }
    }

    // MARK: - Notification Settings Keys

    @Test("Notification settings has all required localization keys")
    func notificationSettingsKeys() throws {
        let keys = try allKeys()
        let required = [
            "notifications", "mealReminders",
            "sleepReminders", "enableQuietHours",
        ]
        for key in required {
            #expect(keys.contains(key), "Missing notification key: \(key)")
            let he = try hebrewValue(for: key)
            #expect(he != nil && !he!.isEmpty, "No Hebrew for notification key: \(key)")
        }
    }

    // MARK: - Appearance Settings Keys

    @Test("Appearance settings has all required localization keys")
    func appearanceSettingsKeys() throws {
        let keys = try allKeys()
        let required = [
            "appearance", "accentColor",
        ]
        for key in required {
            #expect(keys.contains(key), "Missing appearance key: \(key)")
            let he = try hebrewValue(for: key)
            #expect(he != nil && !he!.isEmpty, "No Hebrew for appearance key: \(key)")
        }
    }

    // MARK: - Backup Settings Keys

    @Test("Backup settings has all required localization keys")
    func backupSettingsKeys() throws {
        let keys = try allKeys()
        let required = [
            "backupAndRestore", "exportData", "importData",
        ]
        for key in required {
            #expect(keys.contains(key), "Missing backup key: \(key)")
            let he = try hebrewValue(for: key)
            #expect(he != nil && !he!.isEmpty, "No Hebrew for backup key: \(key)")
        }
    }

    // MARK: - No Hardcoded English in Source

    @Test("No Stepper format strings with hardcoded English labels")
    func noHardcodedStepperStrings() throws {
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let uiDir = cwd
            .appendingPathComponent("Sources")
            .appendingPathComponent("WellnessUI")
            .appendingPathComponent("Screens")

        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: uiDir, includingPropertiesForKeys: nil) else {
            Issue.record("Cannot enumerate Screens directory")
            return
        }

        var violations: [String] = []
        let badPatterns = [
            "Stepper(\"Age:",
            "Stepper(\"Height:",
            "Stepper(\"Sets:",
            "Stepper(\"Reps:",
            "Stepper(\"Rest:",
            "Stepper(\"Days",
        ]

        for case let file as URL in enumerator where file.pathExtension == "swift" {
            let content = try String(contentsOf: file, encoding: .utf8)
            for pattern in badPatterns {
                if content.contains(pattern) {
                    violations.append("\(file.lastPathComponent): contains \(pattern)")
                }
            }
        }

        #expect(violations.isEmpty, "Hardcoded Stepper labels found: \(violations)")
    }

    @Test("No hardcoded 'Exercise' or 'Unknown' fallback strings without localization")
    func noHardcodedFallbacks() throws {
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let uiDir = cwd
            .appendingPathComponent("Sources")
            .appendingPathComponent("WellnessUI")
            .appendingPathComponent("Screens")

        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: uiDir, includingPropertiesForKeys: nil) else {
            Issue.record("Cannot enumerate Screens directory")
            return
        }

        var violations: [String] = []

        for case let file as URL in enumerator where file.pathExtension == "swift" {
            let content = try String(contentsOf: file, encoding: .utf8)
            let lines = content.components(separatedBy: .newlines)
            for (i, line) in lines.enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("//") { continue }
                if trimmed.contains("\"Exercise\"") && !trimmed.contains("localized") {
                    violations.append("\(file.lastPathComponent):\(i+1): hardcoded \"Exercise\"")
                }
                if trimmed.contains("\"Unknown Food\"") && !trimmed.contains("localized") {
                    violations.append("\(file.lastPathComponent):\(i+1): hardcoded \"Unknown Food\"")
                }
                if trimmed.contains("\"Unknown\"") && !trimmed.contains("localized") && !trimmed.contains("//") {
                    violations.append("\(file.lastPathComponent):\(i+1): hardcoded \"Unknown\"")
                }
            }
        }

        #expect(violations.isEmpty, "Hardcoded fallback strings: \(violations)")
    }
}
