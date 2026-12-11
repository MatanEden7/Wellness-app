import Foundation
import Testing
@testable import WellnessUI

@Suite("Hebrew localization quality")
struct HebrewLocalizationQualityTests {

    private func loadCatalog() throws -> [String: Any] {
        let url = try #require(CatalogSource.url)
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

    /// Keys whose Hebrew value is legitimately not Hebrew script.
    ///
    /// An explicit list rather than a tolerance count: a bare `<= 5` silently
    /// absorbs the next genuinely untranslated string, which is exactly the bug
    /// this test exists to catch. Anything added here needs a reason.
    static let nonHebrewByDesign: Set<String> = [
        "wellnessX",      // product name — brands are not translated
        "onboardingBMR",  // acronym, used as-is in Hebrew fitness writing
        "onboardingTDEE", // ditto
        "english",        // language endonym: English is listed as "English"
        "appleHealth",    // Apple's product name — Apple keeps it in English in Hebrew iOS
    ]

    @Test("Hebrew translations contain Hebrew characters")
    func hebrewContainsHebrewChars() throws {
        let translations = try hebrewTranslations()
        let hebrewRange = Character("\u{0590}")...Character("\u{05FF}")
        var nonHebrew: [String] = []

        for (key, value) in translations {
            if Self.nonHebrewByDesign.contains(key) { continue }
            if key == "kcal" || key == "kg" { continue }
            // Was checking the KEY for format specifiers, which meant a value
            // like "× %@ %@" was never actually skipped. The value is what is
            // shown to the user and what needs judging.
            if value.contains("%") || value.contains("×") { continue }
            let hasHebrew = value.contains { hebrewRange.contains($0) }
            let isPureFormatOrNumber = value.allSatisfy {
                $0.isNumber || $0.isWhitespace || $0.isPunctuation || $0 == "%" || $0 == "@" || $0 == "$" || $0 == "l" || $0 == "d" || $0 == "." || $0 == "/"
            }
            if !hasHebrew && !isPureFormatOrNumber && !value.isEmpty {
                nonHebrew.append("\(key): \"\(value)\"")
            }
        }

        #expect(nonHebrew.isEmpty, "Untranslated Hebrew strings: \(nonHebrew.prefix(20))")
    }

    @Test("No Hebrew translations are just the English key echoed back")
    func noEchoedKeys() throws {
        let translations = try hebrewTranslations()
        var echoed: [String] = []

        for (key, value) in translations {
            if key.contains("%") { continue }
            if key == value && !key.isEmpty {
                echoed.append(key)
            }
        }

        #expect(echoed.isEmpty, "Keys echoed as Hebrew translations: \(echoed.sorted().prefix(20))")
    }

    @Test("Hebrew translations for main tabs are correct")
    func tabTranslationsCorrect() throws {
        let translations = try hebrewTranslations()

        #expect(translations["dashboardTab"] == "בית")
        #expect(translations["mealsTab"] == "ארוחות")
        #expect(translations["workoutsTab"] == "אימונים")
        #expect(translations["sleepTab"] == "שינה")
        #expect(translations["calendarTooltip"] == "לוח שנה")
    }

    @Test("Hebrew translations for navigation titles exist")
    func navigationTitleTranslations() throws {
        let translations = try hebrewTranslations()

        let navTitles = [
            "dashboard": "בית",
            "meals": "ארוחות",
            "workouts": "אימונים",
            "sleep": "שינה",
            "settings": "הגדרות",
            "analyticsTitle": "ניתוח נתונים",
        ]

        for (key, expected) in navTitles {
            let actual = translations[key]
            #expect(actual == expected, "\(key): expected \"\(expected)\", got \"\(actual ?? "nil")\"")
        }
    }

    @Test("Nutrition labels have correct Hebrew")
    func nutritionLabels() throws {
        let translations = try hebrewTranslations()

        #expect(translations["protein"] == "חלבון")
        #expect(translations["carbs"] == "פחמימות")
        #expect(translations["fat"] == "שומן")
        #expect(translations["kcal"] == "קק\"ל")
        #expect(translations["calories"] == "קלוריות")
    }

    @Test("Action button labels have correct Hebrew")
    func actionButtonLabels() throws {
        let translations = try hebrewTranslations()

        #expect(translations["save"] == "שמור")
        #expect(translations["cancel"] == "ביטול")
        #expect(translations["delete"] == "מחק")
        #expect(translations["edit"] == "ערוך")
        #expect(translations["add"] == "הוסף")
        #expect(translations["start"] == "התחלה")
        #expect(translations["stop"] == "עצור")
    }

}
