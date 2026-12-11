import Foundation
import Testing
@testable import WellnessUI
import WellnessModels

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
        let allowed = ["kcal", "kg", "lbs", "BMR", "TDEE", "BMI", "RPE", "1RM", "e1RM", "ml", "cm", "OK", "English", "WellnessX", "Apple Health"]
        let real = untranslated.filter { line in !allowed.contains { line.contains("= [\"\($0)\"") } }
        #expect(real.isEmpty, "Screen keys whose Hebrew equals the English: \(real)")
    }

    /// `?? "text"` fallbacks whose literal is data, not display text: a unit stored with the
    /// exercise (looked up through `weightUnitLabel`), a profile enum default, a catalog key.
    private static let allowedFallbacks: Set<String> = ["kg", "maintenance", "other", "themePresetClassic"]

    @Test("No hardcoded 'Exercise' / 'Unknown' fallbacks in screens")
    func noHardcodedFallbacks() throws {
        // Any `?? "…"` with letters in it, not just the three literals once found: the
        // generic literal scan cannot see a fallback because it is not a view argument.
        let fallback = try Regex(#"\?\?\s*"([^"]*)""#)
        var violations: [String] = []
        for file in try SourceAudit.screenFiles() {
            for (i, line) in file.text.components(separatedBy: .newlines).enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("//") { continue }
                for match in line.matches(of: fallback) {
                    let literal = String(match.output[1].substring!)
                    if literal.contains(where: \.isLetter), !Self.allowedFallbacks.contains(literal) {
                        violations.append("\(file.name):\(i + 1): ?? \"\(literal)\"")
                    }
                }
            }
        }
        #expect(violations.isEmpty, "Hardcoded fallback strings: \(violations)")
    }

    // MARK: - Keys the sources do not spell out

    /// A `ChartCard(title: "key")` literal is a `LocalizedStringKey` looked up at run time, so
    /// the generic scans (which look for `bundle: .module`) never see it.
    @Test("Every ChartCard title is a catalog key with English and Hebrew text")
    func chartCardTitlesAreTranslated() throws {
        let strings = try SourceAudit.catalogStrings()
        var titles: [(file: String, key: String)] = []
        for file in try SourceAudit.uiFiles() {
            for call in SourceAudit.calls(named: ["ChartCard"], in: file.text) {
                let args = call.arguments.drop { $0.isWhitespace }
                guard args.hasPrefix("title:") else { continue }
                let literal = SourceAudit.firstLiteralArgument(
                    SourceAudit.Call(name: call.name, arguments: String(args.dropFirst("title:".count)), line: call.line))
                if let literal { titles.append((file.name, literal)) }
            }
        }
        #expect(titles.count >= 4, "found only \(titles.count) ChartCard titles; the scan is broken")
        for (file, key) in titles {
            let entry = try #require(strings[key], "\(file): ChartCard title \"\(key)\" is not in the catalog")
            for language in ["en", "he"] {
                let texts = SourceAudit.localization(entry, language).map(SourceAudit.texts(of:)) ?? []
                #expect(texts.contains { !$0.isEmpty }, "\(file): ChartCard \"\(key)\" has no \(language) text")
            }
        }
    }

    /// Keys the screens build at run time from an enum (`Text(LocalizedStringKey(group.labelKey))`).
    /// The source scan cannot see them, so this derives them from the enums themselves: a
    /// new case without a catalog entry fails here, and a stale hand-written list cannot
    /// (the old muscle / theme lists named keys that no longer exist and missed three muscles).
    static let dynamicKeys: [String] = {
        var keys: [String] = []
        keys += MuscleGroup.allCases.map(\.labelKey)
        keys += ThemePreset.all.map(\.nameKey)
        keys += ThemeToken.allCases.map(\.labelKey)
        keys += ThemeToken.Group.allCases.map(\.headerKey)
        keys += Micronutrient.allCases.map(\.nameKey)
        let units: [Micronutrient.Unit] = [.mg, .mcg]
        keys += units.map(\.labelKey)
        let issues: [ThemeReadability.Issue] = [.textOnBackground(1.0), .textOnSurface(1.0), .accentOnBackground(1.0)]
        keys += issues.map(\.messageKey)
        return keys
    }()

    @Test("Every key an enum supplies exists in the catalog with English and Hebrew text", arguments: dynamicKeys)
    func dynamicKeysAreTranslated(key: String) throws {
        let entry = try #require(try SourceAudit.catalogStrings()[key], "\"\(key)\" is not in the catalog")
        for language in ["en", "he"] {
            let texts = SourceAudit.localization(entry, language).map(SourceAudit.texts(of:)) ?? []
            #expect(texts.contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty }, "\"\(key)\" has no \(language) text")
        }
    }
}
