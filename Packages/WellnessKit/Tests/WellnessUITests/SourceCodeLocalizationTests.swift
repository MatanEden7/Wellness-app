import Foundation
import Testing
@testable import WellnessUI

@Suite("Source code localization audit")
struct SourceCodeLocalizationTests {

    private var screensDir: URL {
        get throws {
            let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            return cwd
                .appendingPathComponent("Sources")
                .appendingPathComponent("WellnessUI")
                .appendingPathComponent("Screens")
        }
    }

    private func allSwiftFiles() throws -> [(URL, String)] {
        let dir = try screensDir
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: dir, includingPropertiesForKeys: nil) else {
            return []
        }
        var files: [(URL, String)] = []
        for case let file as URL in enumerator where file.pathExtension == "swift" {
            let content = try String(contentsOf: file, encoding: .utf8)
            files.append((file, content))
        }
        return files
    }

    @Test("No Text() with multi-word English string literals")
    func noHardcodedTextStrings() throws {
        let files = try allSwiftFiles()
        var violations: [String] = []
        let pattern = try Regex(#"Text\("([A-Z][a-z]+ [a-z])"#)

        for (url, content) in files {
            let lines = content.components(separatedBy: .newlines)
            for (i, line) in lines.enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("//") { continue }
                if trimmed.contains("localized") { continue }
                if trimmed.contains("\\(") { continue }
                if line.contains(try Regex(#"Text\("([A-Z][a-z]+ [a-z]+[^"]*)"#)) {
                    let match = line.firstMatch(of: try Regex(#"Text\("([^"]+)"#))
                    if let m = match {
                        let val = String(m.output[1].substring!)
                        if val.contains(" ") && val.first?.isUppercase == true {
                            violations.append("\(url.lastPathComponent):\(i+1): Text(\"\(val)\")")
                        }
                    }
                }
            }
        }

        #expect(violations.isEmpty, "Hardcoded multi-word Text() strings: \(violations)")
    }

    @Test("No Label() with multi-word English string literals")
    func noHardcodedLabelStrings() throws {
        let files = try allSwiftFiles()
        var violations: [String] = []

        for (url, content) in files {
            let lines = content.components(separatedBy: .newlines)
            for (i, line) in lines.enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("//") { continue }
                if let match = line.firstMatch(of: try Regex(#"Label\("([^"]+)"#)) {
                    let val = String(match.output[1].substring!)
                    if val.contains(" ") && val.first?.isUppercase == true {
                        violations.append("\(url.lastPathComponent):\(i+1): Label(\"\(val)\")")
                    }
                }
            }
        }

        #expect(violations.isEmpty, "Hardcoded multi-word Label() strings: \(violations)")
    }

    @Test("No Button() with multi-word English string literals")
    func noHardcodedButtonStrings() throws {
        let files = try allSwiftFiles()
        var violations: [String] = []

        for (url, content) in files {
            let lines = content.components(separatedBy: .newlines)
            for (i, line) in lines.enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("//") { continue }
                if let match = line.firstMatch(of: try Regex(#"Button\("([^"]+)"#)) {
                    let val = String(match.output[1].substring!)
                    if val.contains(" ") && val.first?.isUppercase == true {
                        violations.append("\(url.lastPathComponent):\(i+1): Button(\"\(val)\")")
                    }
                }
            }
        }

        #expect(violations.isEmpty, "Hardcoded multi-word Button() strings: \(violations)")
    }

    @Test("No Section() with multi-word English string literals")
    func noHardcodedSectionHeaders() throws {
        let files = try allSwiftFiles()
        var violations: [String] = []

        for (url, content) in files {
            let lines = content.components(separatedBy: .newlines)
            for (i, line) in lines.enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("//") { continue }
                if let match = line.firstMatch(of: try Regex(#"Section\("([^"]+)"#)) {
                    let val = String(match.output[1].substring!)
                    if val.contains(" ") && val.first?.isUppercase == true {
                        violations.append("\(url.lastPathComponent):\(i+1): Section(\"\(val)\")")
                    }
                }
            }
        }

        #expect(violations.isEmpty, "Hardcoded multi-word Section() strings: \(violations)")
    }

    @Test("No navigationTitle with multi-word English string literals")
    func noHardcodedNavTitles() throws {
        let files = try allSwiftFiles()
        var violations: [String] = []

        for (url, content) in files {
            let lines = content.components(separatedBy: .newlines)
            for (i, line) in lines.enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("//") { continue }
                if let match = line.firstMatch(of: try Regex(#"navigationTitle\("([^"]+)"#)) {
                    let val = String(match.output[1].substring!)
                    if val.contains(" ") && val.first?.isUppercase == true {
                        violations.append("\(url.lastPathComponent):\(i+1): navigationTitle(\"\(val)\")")
                    }
                }
            }
        }

        #expect(violations.isEmpty, "Hardcoded multi-word navigationTitle() strings: \(violations)")
    }

    @Test("No .searchable(prompt:) with English string literals")
    func noHardcodedSearchPrompts() throws {
        let files = try allSwiftFiles()
        var violations: [String] = []

        for (url, content) in files {
            let lines = content.components(separatedBy: .newlines)
            for (i, line) in lines.enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("//") { continue }
                if let match = line.firstMatch(of: try Regex(#"prompt:\s*"([^"]+)"#)) {
                    let val = String(match.output[1].substring!)
                    if val.contains(" ") && val.first?.isUppercase == true {
                        violations.append("\(url.lastPathComponent):\(i+1): prompt: \"\(val)\")")
                    }
                }
            }
        }

        #expect(violations.isEmpty, "Hardcoded searchable prompts: \(violations)")
    }

    @Test("No TextField/SecureField with English placeholder string")
    func noHardcodedTextFieldPlaceholders() throws {
        let files = try allSwiftFiles()
        var violations: [String] = []

        for (url, content) in files {
            let lines = content.components(separatedBy: .newlines)
            for (i, line) in lines.enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("//") { continue }
                if let match = line.firstMatch(of: try Regex(#"TextField\("([^"]+)"#)) {
                    let val = String(match.output[1].substring!)
                    if val.contains(" ") && val.first?.isUppercase == true {
                        violations.append("\(url.lastPathComponent):\(i+1): TextField(\"\(val)\")")
                    }
                }
            }
        }

        #expect(violations.isEmpty, "Hardcoded TextField placeholders: \(violations)")
    }

    @Test("No .confirmationDialog with English string literals")
    func noHardcodedConfirmationDialogs() throws {
        let files = try allSwiftFiles()
        var violations: [String] = []

        for (url, content) in files {
            let lines = content.components(separatedBy: .newlines)
            for (i, line) in lines.enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("//") { continue }
                if let match = line.firstMatch(of: try Regex(#"confirmationDialog\("([^"]+)"#)) {
                    let val = String(match.output[1].substring!)
                    if val.contains(" ") && val.first?.isUppercase == true {
                        violations.append("\(url.lastPathComponent):\(i+1): confirmationDialog(\"\(val)\")")
                    }
                }
            }
        }

        #expect(violations.isEmpty, "Hardcoded confirmationDialog strings: \(violations)")
    }

    @Test("No .alert with English string literals")
    func noHardcodedAlerts() throws {
        let files = try allSwiftFiles()
        var violations: [String] = []

        for (url, content) in files {
            let lines = content.components(separatedBy: .newlines)
            for (i, line) in lines.enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("//") { continue }
                if let match = line.firstMatch(of: try Regex(#"\.alert\("([^"]+)"#)) {
                    let val = String(match.output[1].substring!)
                    if val.contains(" ") && val.first?.isUppercase == true {
                        violations.append("\(url.lastPathComponent):\(i+1): .alert(\"\(val)\")")
                    }
                }
            }
        }

        #expect(violations.isEmpty, "Hardcoded alert strings: \(violations)")
    }

    @Test("All used xcstrings keys referenced in source exist in the catalog")
    func allReferencedKeysExist() throws {
        let catalogURL = try #require(Bundle.module.url(forResource: "Localizable", withExtension: "xcstrings"))
        let data = try Data(contentsOf: catalogURL)
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        let catalogKeys = Set((json["strings"] as! [String: Any]).keys)

        let files = try allSwiftFiles()
        var missing: [String] = []

        let textPattern = try Regex(#"Text\("([a-zA-Z][a-zA-Z0-9_]+)"\)"#)
        let buttonPattern = try Regex(#"Button\("([a-zA-Z][a-zA-Z0-9_]+)"\)"#)
        let sectionPattern = try Regex(#"Section\("([a-zA-Z][a-zA-Z0-9_]+)"\)"#)

        for (url, content) in files {
            let lines = content.components(separatedBy: .newlines)
            for (i, line) in lines.enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("//") { continue }

                for pattern in [textPattern, buttonPattern, sectionPattern] {
                    for match in line.matches(of: pattern) {
                        let key = String(match.output[1].substring!)
                        if !key.contains(" ") && key.count > 2 && !catalogKeys.contains(key) {
                            let isCamelCase = key.contains(where: { $0.isUppercase }) && key.first?.isLowercase == true
                            if isCamelCase {
                                missing.append("\(url.lastPathComponent):\(i+1): key \"\(key)\" not in xcstrings")
                            }
                        }
                    }
                }
            }
        }

        #expect(missing.isEmpty, "Referenced keys not in catalog: \(missing)")
    }
}
