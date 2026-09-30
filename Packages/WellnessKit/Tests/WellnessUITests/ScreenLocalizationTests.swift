import Foundation
import Testing

/// Screen-by-screen localization coverage. The keys are *derived from the screen
/// sources* (every literal looked up with `bundle: .module`), not from a hand-written
/// list, so a key a screen uses can't drift away from the catalog (TST-6).
@Suite("Screen localization coverage")
struct ScreenLocalizationTests {

    /// Screens whose key set is pinned as a floor so the scan can't silently see none.
    private static let minimumKeys: [String: Int] = [
        "DashboardScreen.swift": 10, "MealsScreen.swift": 15, "WorkoutsScreen.swift": 10,
        "SleepScreen.swift": 8, "CalendarScreen.swift": 5, "AnalyticsScreen.swift": 10,
        "SettingsScreen.swift": 5, "ProfileSettingsScreen.swift": 15, "OnboardingScreen.swift": 30,
        "MealEditorScreen.swift": 5, "WorkoutTemplateEditorScreen.swift": 8, "AddSleepSheet.swift": 3,
        "EventSchedulingSheet.swift": 8, "FoodEditorSheet.swift": 5,
        "NotificationSettingsScreen.swift": 5, "AppearanceSettingsScreen.swift": 2,
        "BackupSettingsScreen.swift": 5,
    ]

    /// Catalog key for each normalized form (`"%lld reps"` for the source literal `"\(n) reps"`).
    private func catalogKeyIndex() throws -> [String: String] {
        Dictionary(try SourceAudit.catalogStrings().keys.map { (SourceAudit.normalizedCatalogKey($0), $0) },
                   uniquingKeysWith: { a, _ in a })
    }

    private func keys(in file: SourceAudit.SourceFile) throws -> [String] {
        let index = try catalogKeyIndex()
        return Array(Set(SourceAudit.localizedKeyReferences(in: file.text).map { ref in
            ref.key.contains("\\(") ? (index[SourceAudit.normalizedSourceKey(ref.key)] ?? ref.key) : ref.key
        })).sorted()
    }

    @Test("Every key a screen uses exists in the catalog with English and Hebrew text")
    func screenKeysAreTranslated() throws {
        let strings = try SourceAudit.catalogStrings()
        var problems: [String] = []
        var total = 0
        for file in try SourceAudit.screenFiles() {
            for key in try keys(in: file) {
                total += 1
                guard let entry = strings[key] else {
                    problems.append("\(file.name): missing key \"\(key)\"")
                    continue
                }
                for language in ["en", "he"] {
                    let texts = SourceAudit.localization(entry, language).map(SourceAudit.texts(of:)) ?? []
                    if texts.isEmpty || texts.contains(where: { $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                        problems.append("\(file.name): \"\(key)\" has no \(language) text")
                    }
                }
            }
        }
        #expect(total > 400, "scanner found only \(total) screen keys")
        #expect(problems.isEmpty, "Screen key problems: \(problems)")
    }

    @Test("The main screens each reference the expected number of keys")
    func mainScreensAreScanned() throws {
        for (name, floor) in Self.minimumKeys {
            let file = try SourceAudit.screen(named: name)      // throws when the screen is gone
            let count = try keys(in: file).count
            #expect(count >= floor, "\(name) references only \(count) catalog keys (expected ≥ \(floor))")
        }
    }

    @Test("Hebrew text of every screen key is not just the English text")
    func hebrewDiffersFromEnglish() throws {
        let strings = try SourceAudit.catalogStrings()
        // Symbols, units and identifiers that are legitimately identical in both languages.
        var untranslated: [String] = []
        for file in try SourceAudit.screenFiles() {
            for key in try keys(in: file) {
                guard let entry = strings[key],
                      let en = SourceAudit.localization(entry, "en").map(SourceAudit.texts(of:)),
                      let he = SourceAudit.localization(entry, "he").map(SourceAudit.texts(of:)),
                      en == he, en.contains(where: { $0.contains(where: \.isLetter) })
                else { continue }
                // Latin letters only, identical in both: candidates for a missed translation.
                if en.allSatisfy({ !$0.unicodeScalars.contains { (0x0590...0x05FF).contains($0.value) } }) {
                    untranslated.append("\(file.name): \(key) = \(en)")
                }
            }
        }
        // A short allow-list of brand / acronym / unit strings that stay Latin in Hebrew.
        let allowed = ["kcal", "kg", "lbs", "BMR", "TDEE", "BMI", "RPE", "1RM", "e1RM", "ml", "cm", "OK", "English", "WellnessX"]
        let real = untranslated.filter { line in !allowed.contains { line.contains("= [\"\($0)\"") } }
        #expect(real.isEmpty, "Screen keys whose Hebrew equals the English: \(real)")
    }

    @Test("No hardcoded 'Exercise' / 'Unknown' fallbacks in screens")
    func noHardcodedFallbacks() throws {
        var violations: [String] = []
        for file in try SourceAudit.screenFiles() {
            for (i, line) in file.text.components(separatedBy: .newlines).enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("//") { continue }
                for literal in ["\"Exercise\"", "\"Unknown Food\"", "\"Unknown\""] where trimmed.contains(literal) && !trimmed.contains("localized") {
                    violations.append("\(file.name):\(i + 1): \(literal)")
                }
            }
        }
        #expect(violations.isEmpty, "Hardcoded fallback strings: \(violations)")
    }
}
