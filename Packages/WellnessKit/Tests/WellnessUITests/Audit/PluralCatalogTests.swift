import Foundation
import Testing

/// L10N-2: count strings are String Catalog plural variations with real Hebrew
/// rules (one / two / other), not "N Foods" with the number bolted on.
@Suite("Plural variations")
struct PluralCatalogTests {
    // A literal list on purpose: these are the count strings L10N-2 converted to plural
    // variations, and the point is that each STAYS one (a key flattened back to a plain
    // "%lld foods" has no plural variations to derive a list from). A new count string
    // belongs here. `screensUsePluralKeys` below ties the list to real call sites.
    private static let countKeys = [
        "%lld reps", "%lld sessions", "%lld workouts", "%lld sets completed",
        "%lld foods", "%lld items", "%lld sets", "%lld exercises",
        "%lld more days to first insight",
    ]

    private func plural(_ key: String, _ language: String) throws -> [String: String] {
        let strings = try SourceAudit.catalogStrings()
        let entry = try #require(strings[key], "missing \(key)")
        let loc = try #require(SourceAudit.localization(entry, language), "\(key) has no \(language)")
        let cases = try #require((loc["variations"] as? [String: Any])?["plural"] as? [String: Any],
                                 "\(key)[\(language)] is not a plural variation")
        return cases.compactMapValues { (($0 as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String }
    }

    @Test("Count strings have English one/other and Hebrew one/two/other")
    func countStringsArePlural() throws {
        for key in Self.countKeys {
            let en = try plural(key, "en")
            let he = try plural(key, "he")
            #expect(Set(en.keys) == ["one", "other"], "\(key) en: \(en.keys.sorted())")
            #expect(Set(he.keys) == ["one", "two", "other"], "\(key) he: \(he.keys.sorted())")
            #expect(en["other"]?.contains("%lld") == true && he["other"]?.contains("%lld") == true, "\(key): other must carry the count")
            #expect(en.values.allSatisfy { !$0.isEmpty } && he.values.allSatisfy { !$0.isEmpty })
        }
    }

    @Test("Hebrew singular and dual read as words, not as a number plus a plural noun")
    func hebrewSingularAndDual() throws {
        let he = try plural("%lld foods", "he")
        #expect(he["one"] == "מזון אחד")
        #expect(he["two"] == "שני מזונות")
        #expect(he["other"] == "%lld מזונות")
        #expect(try plural("%lld sets", "he")["two"] == "שני סטים")
    }

    @Test("The old one/other key pairs are gone")
    func oldKeysRemoved() throws {
        let strings = try SourceAudit.catalogStrings()
        for key in ["foodsCountOne", "foodsCountOther", "itemsCountOne", "itemsCountOther",
                    "repsCount", "sessionsCountFormat", "workoutsCountFormat", "setsCompletedCount"] {
            #expect(strings[key] == nil, "\(key) should have been replaced by a plural variation")
        }
    }

    @Test("Screens use the interpolated plural keys, not String(format:) over a plain key")
    func screensUsePluralKeys() throws {
        let sources = try SourceAudit.screenFiles().map(\.text).joined(separator: "\n")
        for phrase in ["\\(template.items.count) foods", "\\(template.items.count) items",
                       "\\(summary.sessionCount) workouts", "sets completed"] {
            #expect(sources.contains(phrase), "expected a plural call site containing \(phrase)")
        }
        #expect(!sources.contains("func countLabel"))
    }
}
