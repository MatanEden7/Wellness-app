import Foundation

/// The rules in `docs/TESTING.md` that a machine can check. Each rule is a set of
/// regular expressions applied to one comment-stripped source line (plus, for
/// `silent-pass`, a small parser, because the guard often spans lines).
enum HygieneRule: String, CaseIterable, Sendable, CustomStringConvertible {
    case wallClock = "wall-clock"
    case ambientCalendar = "ambient-calendar"
    case sharedDefaults = "shared-defaults"
    case fixedSleep = "fixed-sleep"
    case doubleOutsideContract = "double-outside-contract"
    case silentPass = "silent-pass"
    case xctestInPackage = "xctest-in-package"

    var description: String { rawValue }

    /// Regexes (NSRegularExpression syntax) that make a line a violation.
    var patterns: [String] {
        switch self {
        case .wallClock:
            // `.now` as a value: after whitespace or an opening/separating character, so
            // `clock.now`, `harness.clock.now` and `ContinuousClock().now` are not matched.
            [#"\bDate\(\)"#, #"\bDate\.now\b"#, #"[\s(,:=]\.now\b"#]
        case .ambientCalendar:
            [#"Calendar\.current"#, #"TimeZone\.current"#, #"Locale\.current"#, #"\.autoupdatingCurrent"#]
        case .sharedDefaults:
            [#"UserDefaults\.standard"#, #"\bPreferences\(\)"#]
        case .fixedSleep:
            // `(?<![\w.])` keeps `store.sleep(byId:)` out; `(?<!func )` keeps a declaration
            // named `sleep` (`Fixture.sleep`) out.
            [#"Task\.sleep"#, #"\busleep\("#, #"(?<![\w.])(?<!func )sleep\("#]
        case .doubleOutsideContract:
            [#"\bInMemory[A-Za-z]+Store\("#]
        case .silentPass:
            [] // see `HygieneScanner.silentPassLines`
        case .xctestInPackage:
            [#"^\s*import XCTest"#]
        }
    }

    /// Path prefixes (relative to `Tests/`) the rule does not apply to.
    var exemptPaths: [String] {
        switch self {
        case .fixedSleep: ["WellnessTestSupport/Eventually.swift"]
        case .doubleOutsideContract: ["WellnessPersistenceTests/Contract/", "WellnessTestSupport/"]
        case .silentPass: ["WellnessTestSupport/", "WellnessUITests/Audit/SourceAudit.swift"]
        default: []
        }
    }

    func isExempt(path: String) -> Bool { exemptPaths.contains { path.hasPrefix($0) } }
}

struct HygieneViolation: CustomStringConvertible, Equatable, Sendable {
    let rule: String
    let path: String
    let line: Int
    let text: String
    var description: String { "\(path):\(line): [\(rule)] \(text)" }
}

struct HygieneScan: Sendable {
    var files: [String] = []
    var violations: [HygieneViolation] = []
}

enum HygieneScanner {
    /// `Packages/WellnessKit/Tests`, found from this file's own location, never from
    /// the working directory.
    static let testsDirectory: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()   // TestHygieneTests
        .deletingLastPathComponent()   // Tests

    static var packageManifest: URL {
        testsDirectory.deletingLastPathComponent().appendingPathComponent("Package.swift")
    }

    /// This target's own directory: it contains the patterns as text, so it is not scanned.
    static let ownDirectory = "TestHygieneTests/"

    // MARK: - Lines

    /// `line` without its `//` comment, ignoring a `//` inside a string literal.
    static func strippingComment(_ line: String) -> String {
        let chars = Array(line)
        var inString = false
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if inString {
                if c == "\\" { i += 2; continue }
                if c == "\"" { inString = false }
            } else {
                if c == "\"" { inString = true }
                if c == "/", i + 1 < chars.count, chars[i + 1] == "/" { return String(chars[..<i]) }
            }
            i += 1
        }
        return line
    }

    /// `// hygiene:allow(rule) reason` on the raw line, if any.
    static func allowance(in rawLine: String) -> (rule: String, reason: String)? {
        guard let range = rawLine.range(of: #"//\s*hygiene:allow\(([^)]*)\)(.*)$"#, options: .regularExpression)
        else { return nil }
        let tail = String(rawLine[range])
        guard let open = tail.firstIndex(of: "("), let close = tail.firstIndex(of: ")") else { return nil }
        let rule = String(tail[tail.index(after: open)..<close]).trimmingCharacters(in: .whitespaces)
        let reason = String(tail[tail.index(after: close)...]).trimmingCharacters(in: .whitespaces)
        return (rule, reason)
    }

    /// Each rule's patterns, compiled once (the scan applies them to every line of every file).
    private static let compiled: [HygieneRule: [NSRegularExpression]] = {
        var out: [HygieneRule: [NSRegularExpression]] = [:]
        for rule in HygieneRule.allCases {
            // A pattern that does not compile is a bug in this file: fail loudly.
            out[rule] = rule.patterns.map { try! NSRegularExpression(pattern: $0) }
        }
        return out
    }()

    /// Whether `strippedLine` breaks `rule` (single-line rules only).
    static func matches(_ rule: HygieneRule, _ strippedLine: String) -> Bool {
        let range = NSRange(strippedLine.startIndex..., in: strippedLine)
        return (compiled[rule] ?? []).contains { $0.firstMatch(in: strippedLine, range: range) != nil }
    }

    // MARK: - guard … else { return }

    /// 1-based lines of every `guard … else { return }` in `source` (comments already
    /// stripped), wherever the condition wraps. The `else` is the first one outside
    /// any (), [] or {} opened after the `guard`.
    static func silentPassLines(in source: String) -> [Int] {
        let s = Array(source)
        var out: [Int] = []
        var i = 0
        var line = 1
        var inString = false
        while i < s.count {
            let c = s[i]
            if c == "\n" { line += 1 }
            if inString {
                if c == "\\" { i += 2; continue }
                if c == "\"" { inString = false }
                i += 1
                continue
            }
            if c == "\"" { inString = true; i += 1; continue }
            if c == "g", isKeyword("guard", in: s, at: i) {
                if let elseEnd = elseAfterGuard(in: s, from: i + 5), blockIsBareReturn(in: s, from: elseEnd) {
                    out.append(line)
                }
                i += 5
                continue
            }
            i += 1
        }
        return out
    }

    private static func isKeyword(_ word: String, in s: [Character], at i: Int) -> Bool {
        let w = Array(word)
        guard i + w.count <= s.count, Array(s[i..<(i + w.count)]) == w else { return false }
        func isIdent(_ c: Character) -> Bool { c.isLetter || c.isNumber || c == "_" }
        if i > 0, isIdent(s[i - 1]) { return false }
        if i + w.count < s.count, isIdent(s[i + w.count]) { return false }
        return true
    }

    /// Index just after the `else` that ends a guard condition starting at `from`.
    private static func elseAfterGuard(in s: [Character], from: Int) -> Int? {
        var depth = 0
        var i = from
        var inString = false
        while i < s.count {
            let c = s[i]
            if inString {
                if c == "\\" { i += 2; continue }
                if c == "\"" { inString = false }
                i += 1
                continue
            }
            switch c {
            case "\"": inString = true
            case "(", "[", "{": depth += 1
            case ")", "]", "}": depth -= 1; if depth < 0 { return nil }
            default:
                if depth == 0, c == "e", isKeyword("else", in: s, at: i) { return i + 4 }
            }
            i += 1
        }
        return nil
    }

    private static func blockIsBareReturn(in s: [Character], from: Int) -> Bool {
        var i = from
        while i < s.count, s[i].isWhitespace { i += 1 }
        guard i < s.count, s[i] == "{" else { return false }
        i += 1
        while i < s.count, s[i].isWhitespace { i += 1 }
        guard isKeyword("return", in: s, at: i) else { return false }
        i += 6
        while i < s.count, s[i].isWhitespace { i += 1 }
        return i < s.count && s[i] == "}"
    }

    // MARK: - Files

    /// Every `.swift` file under `Tests/` except this target and the golden `Corpus`.
    static func swiftFiles(under root: URL = testsDirectory) -> [(relativePath: String, url: URL)] {
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { return [] }
        var out: [(String, URL)] = []
        let prefix = root.path.hasSuffix("/") ? root.path : root.path + "/"
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let relative = url.path.hasPrefix(prefix) ? String(url.path.dropFirst(prefix.count)) : url.path
            if relative.hasPrefix(ownDirectory) || relative.contains("/Corpus/") { continue }
            out.append((relative, url))
        }
        return out.sorted { $0.0 < $1.0 }
    }

    /// Scans `files` (or every test file). Violations are `path:line: text`.
    static func scan(files: [(relativePath: String, url: URL)] = swiftFiles()) throws -> HygieneScan {
        var result = HygieneScan()
        for (path, url) in files {
            result.files.append(path)
            let source = try String(contentsOf: url, encoding: .utf8)
            let rawLines = source.components(separatedBy: "\n")
            result.violations += violations(inSource: source, rawLines: rawLines, path: path)
        }
        return result
    }

    /// The violations in one file's text; `path` is relative to `Tests/` (exemptions use it).
    static func violations(inSource source: String, rawLines: [String], path: String) -> [HygieneViolation] {
        var out: [HygieneViolation] = []
        var stripped: [String] = []
        var allows: [Int: (rule: String, reason: String)] = [:]
        var inBlockString = false
        for (index, raw) in rawLines.enumerated() {
            let number = index + 1
            if let allow = allowance(in: raw) {
                allows[number] = allow
                if allow.reason.isEmpty {
                    out.append(HygieneViolation(
                        rule: "allow-without-reason", path: path, line: number,
                        text: raw.trimmingCharacters(in: .whitespaces)))
                }
                if HygieneRule(rawValue: allow.rule) == nil {
                    out.append(HygieneViolation(
                        rule: "allow-unknown-rule", path: path, line: number,
                        text: raw.trimmingCharacters(in: .whitespaces)))
                }
            }
            // Lines inside a `"""` block are data (sample source), not code.
            let tripleQuotes = raw.components(separatedBy: "\"\"\"").count - 1
            let insideBlock = inBlockString
            if tripleQuotes % 2 == 1 { inBlockString.toggle() }
            stripped.append(insideBlock || tripleQuotes > 0 ? "" : strippingComment(raw))
        }
        func allowed(_ rule: HygieneRule, line: Int) -> Bool {
            guard let allow = allows[line], allow.rule == rule.rawValue else { return false }
            return !allow.reason.isEmpty
        }
        for rule in HygieneRule.allCases where !rule.isExempt(path: path) {
            if rule == .silentPass {
                for line in silentPassLines(in: stripped.joined(separator: "\n")) where !allowed(rule, line: line) {
                    out.append(HygieneViolation(
                        rule: rule.rawValue, path: path, line: line,
                        text: rawLines[line - 1].trimmingCharacters(in: .whitespaces)))
                }
                continue
            }
            for (index, line) in stripped.enumerated() where matches(rule, line) && !allowed(rule, line: index + 1) {
                out.append(HygieneViolation(
                    rule: rule.rawValue, path: path, line: index + 1,
                    text: rawLines[index].trimmingCharacters(in: .whitespaces)))
            }
        }
        return out
    }

    /// `.testTarget(name: "X"` entries in the manifest, plus the support library.
    static func expectedTargetDirectories() throws -> [String] {
        let manifest = try String(contentsOf: packageManifest, encoding: .utf8)
        let regex = try NSRegularExpression(pattern: #"\.testTarget\(\s*name:\s*"([A-Za-z]+)""#)
        let range = NSRange(manifest.startIndex..., in: manifest)
        var names = regex.matches(in: manifest, range: range).compactMap { match -> String? in
            Range(match.range(at: 1), in: manifest).map { String(manifest[$0]) }
        }
        names.append("WellnessTestSupport")
        return names.filter { $0 != "TestHygieneTests" }
    }
}
