import Foundation
import Testing
@testable import WellnessUI

@Suite("Localization parity")
struct LocalizationParityTests {

    private let xcstringsURL: URL? = Bundle.module.url(
        forResource: "Localizable",
        withExtension: "xcstrings"
    )

    private func loadCatalog() throws -> [String: Any] {
        let url = try #require(xcstringsURL)
        let data = try Data(contentsOf: url)
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        return json["strings"] as! [String: Any]
    }

    @Test("Every key has both en and he translations")
    func everyKeyHasBothLanguages() throws {
        let strings = try loadCatalog()
        var missingHe: [String] = []
        var missingEn: [String] = []

        for (key, value) in strings {
            guard let entry = value as? [String: Any],
                  let localizations = entry["localizations"] as? [String: Any] else {
                missingEn.append(key)
                missingHe.append(key)
                continue
            }
            if localizations["en"] == nil { missingEn.append(key) }
            if localizations["he"] == nil { missingHe.append(key) }
        }

        #expect(missingEn.isEmpty, "Keys missing English: \(missingEn.sorted())")
        #expect(missingHe.isEmpty, "Keys missing Hebrew: \(missingHe.sorted())")
    }

    @Test("No empty translation values")
    func noEmptyValues() throws {
        let strings = try loadCatalog()
        var empties: [String] = []

        for (key, value) in strings {
            guard let entry = value as? [String: Any],
                  let localizations = entry["localizations"] as? [String: Any] else { continue }
            for (lang, locValue) in localizations {
                guard let loc = locValue as? [String: Any],
                      let unit = loc["stringUnit"] as? [String: Any],
                      let text = unit["value"] as? String else { continue }
                if text.trimmingCharacters(in: .whitespaces).isEmpty {
                    empties.append("\(key)[\(lang)]")
                }
            }
        }

        #expect(empties.isEmpty, "Empty translations: \(empties.sorted())")
    }

    @Test("The specifier pattern matches %.1f-style and length-modified specifiers")
    func specifierPatternSelfCheck() throws {
        let pattern = try Regex(#"%(?:\d+\$)?[-+0#]*\d*(?:\.\d+)?(?:hh|h|ll|l|z|q)?[dDiuUxXoOfFeEgGcCsS@]"#)
        let text = "a %.1f b %+.2f c %02d d %lld e %1$@ f %@ g %5.1f"
        #expect(text.matches(of: pattern).map { String(text[$0.range]) }
                == ["%.1f", "%+.2f", "%02d", "%lld", "%1$@", "%@", "%5.1f"])
    }

    @Test("Key count matches expected range")
    func keyCount() throws {
        let strings = try loadCatalog()
        #expect(strings.count >= 1050, "Expected ≥1050 keys, got \(strings.count)")
    }

    @Test("Format specifiers match between en and he")
    func formatSpecifiersParity() throws {
        let strings = try loadCatalog()
        // Full printf-style specifiers: flags, width, precision and length modifiers
        // included, so `%.1f`, `%+.1f`, `%02d`, `%lld` and `%1$@` are all matched (TST-8).
        let specPattern = try Regex(#"%(?:\d+\$)?[-+0#]*\d*(?:\.\d+)?(?:hh|h|ll|l|z|q)?[dDiuUxXoOfFeEgGcCsS@]"#)
        var mismatches: [String] = []

        /// The text to compare: the plain value, or the `other` plural variant
        /// (`one` / `two` may legitimately drop the number: "פריט אחד").
        func comparable(_ loc: [String: Any]?) -> String? {
            guard let loc else { return nil }
            if let unit = loc["stringUnit"] as? [String: Any], let v = unit["value"] as? String { return v }
            let plural = (loc["variations"] as? [String: Any])?["plural"] as? [String: Any]
            return ((plural?["other"] as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String
        }

        for (key, value) in strings {
            guard let enText = comparable(SourceAudit.localization(value, "en")),
                  let heText = comparable(SourceAudit.localization(value, "he")) else { continue }

            let enSpecs = enText.matches(of: specPattern).map { String(enText[$0.range]) }.sorted()
            let heSpecs = heText.matches(of: specPattern).map { String(heText[$0.range]) }.sorted()

            if enSpecs != heSpecs {
                mismatches.append("\(key): en=\(enSpecs) he=\(heSpecs)")
            }
        }

        #expect(mismatches.isEmpty, "Format specifier mismatches: \(mismatches)")
    }
}
