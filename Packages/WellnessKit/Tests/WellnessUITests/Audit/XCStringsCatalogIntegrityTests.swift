import Foundation
import Testing
@testable import WellnessUI

@Suite("XCStrings catalog integrity")
struct XCStringsCatalogIntegrityTests {

    private func loadCatalog() throws -> [String: Any] {
        let url = try #require(Bundle.module.url(forResource: "Localizable", withExtension: "xcstrings"))
        let data = try Data(contentsOf: url)
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        return json["strings"] as! [String: Any]
    }

    @Test("Catalog has valid JSON structure")
    func validStructure() throws {
        let url = try #require(Bundle.module.url(forResource: "Localizable", withExtension: "xcstrings"))
        let data = try Data(contentsOf: url)
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        #expect(json["sourceLanguage"] as? String == "en")
        #expect(json["version"] as? String == "1.0")
        let strings = json["strings"] as? [String: Any]
        #expect(strings != nil)
        #expect(!(strings ?? [:]).isEmpty)   // a non-empty catalog; the other suites fail on any key that goes missing
    }

    @Test("No duplicate keys with different casing")
    func noDuplicateCasing() throws {
        let strings = try loadCatalog()
        let lowercased = strings.keys.map { $0.lowercased() }
        let unique = Set(lowercased)

        var duplicates: [String] = []
        for key in unique {
            let matches = strings.keys.filter { $0.lowercased() == key }
            if matches.count > 1 {
                duplicates.append(matches.joined(separator: " vs "))
            }
        }

        #expect(duplicates.isEmpty, "Keys with duplicate casing: \(duplicates)")
    }

    @Test("No leading or trailing whitespace in translations")
    func noWhitespaceIssues() throws {
        let strings = try loadCatalog()
        var issues: [String] = []

        for (key, value) in strings {
            guard let entry = value as? [String: Any],
                  let locs = entry["localizations"] as? [String: Any] else { continue }
            for (lang, locValue) in locs {
                guard let loc = locValue as? [String: Any],
                      let unit = loc["stringUnit"] as? [String: Any],
                      let text = unit["value"] as? String else { continue }
                if text != text.trimmingCharacters(in: .whitespaces) && !text.isEmpty {
                    issues.append("\(key)[\(lang)]: has leading/trailing whitespace")
                }
            }
        }

        #expect(issues.isEmpty, "Whitespace issues: \(issues.prefix(20))")
    }

    @Test("No HTML entities in translations")
    func noHTMLEntities() throws {
        let strings = try loadCatalog()
        var issues: [String] = []

        for (key, value) in strings {
            guard let entry = value as? [String: Any],
                  let locs = entry["localizations"] as? [String: Any] else { continue }
            for (lang, locValue) in locs {
                guard let loc = locValue as? [String: Any],
                      let unit = loc["stringUnit"] as? [String: Any],
                      let text = unit["value"] as? String else { continue }
                if text.contains("&amp;") || text.contains("&lt;") || text.contains("&gt;") || text.contains("&nbsp;") {
                    issues.append("\(key)[\(lang)]: contains HTML entity")
                }
            }
        }

        #expect(issues.isEmpty, "HTML entities found: \(issues)")
    }

    @Test("Hebrew translations don't contain unmatched parentheses or brackets")
    func noUnmatchedBrackets() throws {
        let strings = try loadCatalog()
        var issues: [String] = []

        for (key, value) in strings {
            guard let entry = value as? [String: Any],
                  let locs = entry["localizations"] as? [String: Any],
                  let he = locs["he"] as? [String: Any],
                  let unit = he["stringUnit"] as? [String: Any],
                  let text = unit["value"] as? String else { continue }

            let openParens = text.filter { $0 == "(" }.count
            let closeParens = text.filter { $0 == ")" }.count
            if openParens != closeParens {
                issues.append("\(key): unmatched parentheses in \"\(text)\"")
            }

            let openBrackets = text.filter { $0 == "[" }.count
            let closeBrackets = text.filter { $0 == "]" }.count
            if openBrackets != closeBrackets {
                issues.append("\(key): unmatched brackets in \"\(text)\"")
            }
        }

        #expect(issues.isEmpty, "Unmatched brackets: \(issues)")
    }

    @Test("Hebrew text direction markers are consistent")
    func hebrewDirectionConsistency() throws {
        let strings = try loadCatalog()
        var issues: [String] = []

        for (key, value) in strings {
            guard let entry = value as? [String: Any],
                  let locs = entry["localizations"] as? [String: Any],
                  let he = locs["he"] as? [String: Any],
                  let unit = he["stringUnit"] as? [String: Any],
                  let text = unit["value"] as? String else { continue }

            let rtlMarkers = text.filter { $0 == "\u{200F}" }.count
            let ltrMarkers = text.filter { $0 == "\u{200E}" }.count
            if rtlMarkers > 0 || ltrMarkers > 0 {
                issues.append("\(key): has \(rtlMarkers) RTL + \(ltrMarkers) LTR markers")
            }
        }

        // No tolerance: Hebrew text takes its direction from the script, never from a mark.
        #expect(issues.isEmpty, "Direction markers in Hebrew: \(issues.prefix(10))")
    }

    @Test("Plural forms use correct format specifiers")
    func pluralFormsCorrect() throws {
        let strings = try loadCatalog()
        var issues: [String] = []

        for (key, value) in strings {
            guard let entry = value as? [String: Any],
                  let locs = entry["localizations"] as? [String: Any] else { continue }

            for (lang, locValue) in locs {
                guard let loc = locValue as? [String: Any],
                      let unit = loc["stringUnit"] as? [String: Any],
                      let text = unit["value"] as? String else { continue }

                if text.contains("%lld") && text.contains("%d") {
                    issues.append("\(key)[\(lang)]: mixed %lld and %d specifiers")
                }
            }
        }

        #expect(issues.isEmpty, "Mixed format specifiers: \(issues)")
    }

    @Test("Key naming conventions are consistent")
    func keyNamingConventions() throws {
        let strings = try loadCatalog()
        var nonConforming: [String] = []

        for key in strings.keys {
            if key.contains(" ") || key.contains("%") || key.contains("×") { continue }
            if key.contains("_") && key.first?.isLowerCase != true {
                nonConforming.append(key)
            }
        }

        #expect(nonConforming.isEmpty, "Non-conforming key names: \(nonConforming.sorted().prefix(20))")
    }
}

extension Character {
    var isLowerCase: Bool {
        String(self) == String(self).lowercased() && String(self) != String(self).uppercased()
    }
}
