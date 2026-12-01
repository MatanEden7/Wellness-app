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

    @Test("Hebrew translations don't start with Latin characters (except format specifiers)")
    func noLatinLeading() throws {
        let translations = try hebrewTranslations()
        var issues: [String] = []

        for (key, value) in translations {
            guard !value.isEmpty else { continue }
            if key.contains("%") { continue }
            // The same by-design list the Hebrew-script test uses (brand, acronyms, "English"):
            // a count tolerance here let the next real untranslated string through.
            if HebrewLocalizationQualityTests.nonHebrewByDesign.contains(key) { continue }
            let first = value.first!
            if first.isASCII && first.isLetter {
                issues.append("\(key): starts with '\(first)' → \"\(value)\"")
            }
        }

        #expect(issues.isEmpty, "Hebrew translations starting with Latin chars: \(issues.prefix(20))")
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

}
