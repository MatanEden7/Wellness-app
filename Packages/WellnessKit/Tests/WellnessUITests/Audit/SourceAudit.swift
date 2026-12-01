import Foundation
import Testing

/// Shared plumbing for the source-scanning localization tests (TST-5…TST-8).
/// Sources are located from `#filePath`, never from the working directory, and a
/// file that can't be found is an error — a scan that silently finds nothing
/// used to pass.
enum SourceAudit {
    struct AuditError: Error, CustomStringConvertible {
        let description: String
    }

    struct SourceFile {
        let url: URL
        let text: String
        var name: String { url.lastPathComponent }
    }

    /// `<package>/Sources/WellnessUI`.
    static let uiSourcesDirectory: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()        // Audit
        .deletingLastPathComponent()        // WellnessUITests
        .deletingLastPathComponent()        // Tests
        .deletingLastPathComponent()        // WellnessKit
        .appendingPathComponent("Sources")
        .appendingPathComponent("WellnessUI")

    static let screensDirectory = uiSourcesDirectory.appendingPathComponent("Screens")

    static func swiftFiles(in directory: URL) throws -> [SourceFile] {
        guard FileManager.default.fileExists(atPath: directory.path),
              let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil)
        else { throw AuditError(description: "source directory not found: \(directory.path)") }
        var files: [SourceFile] = []
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            files.append(SourceFile(url: url, text: try String(contentsOf: url, encoding: .utf8)))
        }
        guard !files.isEmpty else { throw AuditError(description: "no Swift files under \(directory.path)") }
        return files.sorted { $0.url.path < $1.url.path }
    }

    static func screenFiles() throws -> [SourceFile] { try swiftFiles(in: screensDirectory) }
    static func uiFiles() throws -> [SourceFile] { try swiftFiles(in: uiSourcesDirectory) }

    /// The named source file; throws (so the test fails) when it isn't there.
    static func screen(named name: String) throws -> SourceFile {
        guard let file = try screenFiles().first(where: { $0.name == name }) else {
            throw AuditError(description: "\(name) not found under \(screensDirectory.path)")
        }
        return file
    }

    // MARK: - Catalog

    static func catalogStrings() throws -> [String: Any] {
        let url = uiSourcesDirectory.appendingPathComponent("Resources/Localizable.xcstrings")
        let data = try Data(contentsOf: url)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let strings = json["strings"] as? [String: Any]
        else { throw AuditError(description: "malformed catalog at \(url.path)") }
        return strings
    }

    /// Every text a localization carries: its plain value, or each plural variant.
    static func texts(of localization: [String: Any]) -> [String] {
        var out: [String] = []
        if let unit = localization["stringUnit"] as? [String: Any], let v = unit["value"] as? String {
            out.append(v)
        }
        if let variations = localization["variations"] as? [String: Any] {
            for (_, group) in variations {
                guard let cases = group as? [String: Any] else { continue }
                for (_, variant) in cases {
                    if let v = variant as? [String: Any] { out.append(contentsOf: texts(of: v)) }
                }
            }
        }
        return out
    }

    static func localization(_ entry: Any?, _ language: String) -> [String: Any]? {
        ((entry as? [String: Any])?["localizations"] as? [String: Any])?[language] as? [String: Any]
    }

    /// A catalog key with every printf specifier collapsed to `%`, so
    /// `"%lld reps"` and the source literal `"\(n) reps"` compare equal.
    static func normalizedCatalogKey(_ key: String) -> String {
        key.replacingOccurrences(of: specifierPattern, with: "%", options: .regularExpression)
    }

    /// A full printf-style specifier: flags, width, precision and length modifiers included, so
    /// `%.1f`, `%+.1f`, `%02d`, `%lld` and `%1$@` all match (TST-8). One pattern for every audit.
    static let specifierPattern = #"%(?:\d+\$)?[-+0#]*\d*(?:\.\d+)?(?:hh|h|ll|l|z|q)?[dDiuUxXoOfFeEgGcCsS@]"#

    /// A source literal used as a key: every `\( … )` interpolation becomes `%`.
    static func normalizedSourceKey(_ raw: String) -> String {
        var out = ""
        let s = Array(raw)
        var i = 0
        while i < s.count {
            if s[i] == "\\", i + 1 < s.count, s[i + 1] == "(", let close = matchingParen(in: s, openAt: i + 1) {
                out += "%"
                i = close + 1
                continue
            }
            out.append(s[i])
            i += 1
        }
        return out
    }

    // MARK: - Lexing

    /// A `"…"` literal starting at `start` (which must be the opening quote).
    /// `raw` is the text between the quotes; `end` is the index after the closing quote.
    /// Interpolations `\( … )` may contain nested quotes and parentheses.
    static func stringLiteral(in s: [Character], at start: Int) -> (raw: String, end: Int)? {
        guard start < s.count, s[start] == "\"" else { return nil }
        var i = start + 1
        var raw = ""
        while i < s.count {
            let c = s[i]
            if c == "\\", i + 1 < s.count {
                if s[i + 1] == "(" {
                    guard let close = matchingParen(in: s, openAt: i + 1) else { return nil }
                    raw += String(s[i...close])
                    i = close + 1
                    continue
                }
                raw += String(s[i...(i + 1)])
                i += 2
                continue
            }
            if c == "\"" { return (raw, i + 1) }
            if c == "\n" { return nil }
            raw.append(c)
            i += 1
        }
        return nil
    }

    /// Index of the `)` matching the `(` at `openAt`, skipping string literals.
    static func matchingParen(in s: [Character], openAt: Int) -> Int? {
        var depth = 0
        var i = openAt
        while i < s.count {
            let c = s[i]
            if c == "\"" {
                guard let lit = stringLiteral(in: s, at: i) else { return nil }
                i = lit.end
                continue
            }
            if c == "(" { depth += 1 }
            if c == ")" {
                depth -= 1
                if depth == 0 { return i }
            }
            i += 1
        }
        return nil
    }

    /// `raw` with every `\( … )` interpolation removed.
    static func withoutInterpolations(_ raw: String) -> String {
        let s = Array(raw)
        var out = ""
        var i = 0
        while i < s.count {
            if s[i] == "\\", i + 1 < s.count, s[i + 1] == "(", let close = matchingParen(in: s, openAt: i + 1) {
                i = close + 1
                continue
            }
            out.append(s[i])
            i += 1
        }
        return out
    }

    struct Call {
        let name: String
        let arguments: String   // text between the parentheses
        let line: Int
    }

    /// Calls `name(…)` of the given (view / modifier) names. A view name must not
    /// be preceded by an identifier character or `.`; a modifier (lowercase first
    /// letter) may follow a `.`.
    static func calls(named names: [String], in text: String) -> [Call] {
        let s = Array(text)
        var out: [Call] = []
        var lineStarts: [Int] = [0]
        for (i, c) in s.enumerated() where c == "\n" { lineStarts.append(i + 1) }
        func line(of index: Int) -> Int {
            var lo = 0, hi = lineStarts.count - 1
            while lo < hi {
                let mid = (lo + hi + 1) / 2
                if lineStarts[mid] <= index { lo = mid } else { hi = mid - 1 }
            }
            return lo + 1
        }
        let nameChars = names.map { ($0, Array($0)) }
        var i = 0
        var inLineComment = false
        while i < s.count {
            let c = s[i]
            if c == "\n" { inLineComment = false }
            if inLineComment { i += 1; continue }
            if c == "/", i + 1 < s.count, s[i + 1] == "/" { inLineComment = true; i += 2; continue }
            if c == "\"" {
                guard let lit = stringLiteral(in: s, at: i) else { i += 1; continue }
                i = lit.end
                continue
            }
            guard c.isLetter else { i += 1; continue }
            for (name, n) in nameChars {
                guard s[i] == n[0], i + n.count < s.count, s[i + n.count] == "(" else { continue }
                var same = true
                for k in 1..<n.count where s[i + k] != n[k] { same = false; break }
                guard same else { continue }
                if i > 0 {
                    let p = s[i - 1]
                    let isModifier = name.first?.isLowercase == true
                    if p.isLetter || p.isNumber || p == "_" { continue }
                    if p == ".", !isModifier { continue }
                }
                guard let close = matchingParen(in: s, openAt: i + n.count) else { continue }
                out.append(Call(name: name, arguments: String(s[(i + n.count + 1)..<close]), line: line(of: i)))
            }
            i += 1
        }
        return out
    }

    /// The first argument when it is a plain string literal.
    static func firstLiteralArgument(_ call: Call) -> String? {
        let s = Array(call.arguments)
        var i = 0
        while i < s.count, s[i].isWhitespace { i += 1 }
        return stringLiteral(in: s, at: i)?.raw
    }

    /// Every string literal in `text` that is directly followed by `bundle: .module`
    /// (optionally after `table:`) — i.e. a localized key looked up in this package.
    static func localizedKeyReferences(in text: String) -> [(key: String, line: Int)] {
        let s = Array(text)
        var out: [(String, Int)] = []
        var line = 1
        var i = 0
        var inLineComment = false
        while i < s.count {
            let c = s[i]
            if c == "\n" { line += 1; inLineComment = false; i += 1; continue }
            if inLineComment { i += 1; continue }
            if c == "/", i + 1 < s.count, s[i + 1] == "/" { inLineComment = true; i += 2; continue }
            guard c == "\"" else { i += 1; continue }
            guard let lit = stringLiteral(in: s, at: i) else { i += 1; continue }
            var j = lit.end
            while j < s.count, s[j] == " " || s[j] == "\t" || s[j] == "\n" { j += 1 }
            if j < s.count, s[j] == "," {
                j += 1
                while j < s.count, s[j].isWhitespace { j += 1 }
                if String(s[j...].prefix(6)) == "table:" {
                    while j < s.count, s[j] != "," { j += 1 }
                    j += 1
                    while j < s.count, s[j].isWhitespace { j += 1 }
                }
                if String(s[j...].prefix(15)) == "bundle: .module" {
                    out.append((lit.raw, line))
                }
            }
            line += lit.raw.filter { $0 == "\n" }.count
            i = lit.end
        }
        return out
    }
}
