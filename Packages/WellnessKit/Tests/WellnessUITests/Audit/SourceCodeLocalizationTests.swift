import Foundation
import Testing

/// Scans the WellnessUI sources (located through `#filePath`) for user-visible text
/// that isn't localized, and for localized keys that don't exist (TST-5).
@Suite("Source code localization audit")
struct SourceCodeLocalizationTests {

    // View / modifier initializers whose first string argument is user-visible.
    private static let visibleTextCalls = [
        "Text", "Label", "Button", "Section", "TextField", "SecureField", "Toggle", "Picker",
        "Stepper", "Menu", "LabeledContent", "NavigationLink", "ContentUnavailableView",
        "DisclosureGroup", "Link", "ShareLink", "ProgressView", "Gauge", "DatePicker",
        "navigationTitle", "accessibilityLabel", "accessibilityHint", "accessibilityValue",
        "help", "alert", "confirmationDialog", "searchable", "value",
        // Screen helpers whose first parameter is a display label (the dashboard once passed
        // "P" / "C" / "F" here; a deny-list of those literals was the only guard).
        "macroRow",
    ]

    /// Literals that are legitimately not translated: pure symbols and numbers,
    /// and placeholders that are examples rather than words.
    private static let allowedLiterals: Set<String> = ["ABC-123"]

    /// True when `literal` (interpolations removed) still contains a word.
    private static func containsWords(_ literal: String) -> Bool {
        let stripped = SourceAudit.withoutInterpolations(literal)
        return stripped.contains { $0.isLetter }
    }

    // MARK: - Keys exist (TST-5)

    @Test("Every localized key used in source exists in the catalog")
    func allReferencedKeysExist() throws {
        let catalogKeys = Set(try SourceAudit.catalogStrings().keys)
        let normalizedCatalogKeys = Set(catalogKeys.map(SourceAudit.normalizedCatalogKey))
        var missing: [String] = []
        var found = 0
        for file in try SourceAudit.uiFiles() {
            for ref in SourceAudit.localizedKeyReferences(in: file.text) {
                found += 1
                // Interpolated literals ("\(n) reps") are matched against the catalog
                // key with its specifiers collapsed ("%lld reps").
                let exists = ref.key.contains("\\(")
                    ? normalizedCatalogKeys.contains(SourceAudit.normalizedSourceKey(ref.key))
                    : catalogKeys.contains(ref.key)
                if !exists {
                    missing.append("\(file.name):\(ref.line): \"\(ref.key)\"")
                }
            }
        }
        // The scanner must actually see the call sites (it used to match none).
        #expect(found > 500, "only \(found) `bundle: .module` call sites matched; the scanner is broken")
        #expect(missing.isEmpty, "Keys used in source but missing from the catalog: \(missing)")
    }

    @Test("The key scanner matches Text and String(localized:) call sites")
    func scannerSelfCheck() {
        let sample = """
        Text("alpha", bundle: .module)
        let s = String(localized: "beta", bundle: .module)
        let t = String(localized: "gamma \\(x)", table: nil, bundle: .module)
        // Text("commented", bundle: .module)
        Text("no bundle")
        """
        let keys = SourceAudit.localizedKeyReferences(in: sample).map(\.key)
        #expect(keys == ["alpha", "beta", "gamma \\(x)"])
    }

    // MARK: - Hardcoded English (TST-5)

    /// Any user-visible literal without `bundle: .module` that contains letters:
    /// either untranslated English or a key looked up in the wrong bundle.
    /// Interpolated literals ("\(n) kg") are included.
    @Test("No user-visible literal with words outside the localized catalog")
    func noHardcodedVisibleStrings() throws {
        var violations: [String] = []
        var localizedCalls = 0
        for file in try SourceAudit.uiFiles() {
            for call in SourceAudit.calls(named: Self.visibleTextCalls, in: file.text) {
                if call.arguments.contains("bundle: .module") { localizedCalls += 1; continue }
                if call.arguments.contains("verbatim:") { continue }
                guard let literal = SourceAudit.firstLiteralArgument(call) else { continue }
                if Self.allowedLiterals.contains(literal) { continue }
                if Self.containsWords(literal) {
                    violations.append("\(file.name):\(call.line): \(call.name)(\"\(literal)\")")
                }
            }
        }
        #expect(localizedCalls > 400, "scanner saw only \(localizedCalls) localized calls; it is not reading the sources")
        #expect(violations.isEmpty, "User-visible strings outside the catalog: \(violations)")
    }

    @Test("The hardcoded-text scanner does not skip interpolated lines")
    func hardcodedScannerSelfCheck() {
        let sample = """
        Text("\\(count) items")
        Label("Sets \\(n)", systemImage: "x")
        Text("\\(n)")
        Text("ok", bundle: .module)
        """
        let flagged = SourceAudit.calls(named: Self.visibleTextCalls, in: sample).filter { call in
            !call.arguments.contains("bundle: .module")
                && (SourceAudit.firstLiteralArgument(call).map(Self.containsWords) ?? false)
        }
        #expect(flagged.map(\.line) == [1, 2])
    }

    /// `String(format: "%.1f kg", …)` and friends: units and words inside format
    /// strings that never reach the catalog.
    @Test("No String(format:) literal carries English words or unit suffixes")
    func noEnglishInFormatStrings() throws {
        var violations: [String] = []
        for file in try SourceAudit.uiFiles() {
            for call in SourceAudit.calls(named: ["String"], in: file.text) {
                guard call.arguments.hasPrefix("format:") else { continue }
                let rest = call.arguments.dropFirst("format:".count).drop { $0.isWhitespace }
                guard let literal = SourceAudit.firstLiteralArgument(
                    SourceAudit.Call(name: "String", arguments: String(rest), line: call.line)
                ) else { continue }
                let words = SourceAudit.withoutInterpolations(literal)
                    .replacingOccurrences(of: #"%[-+ 0-9.#]*(?:l{0,2}[dDiuUfFeEgGxXoOcCsS@])"#, with: "", options: .regularExpression)
                if words.contains(where: \.isLetter) {
                    violations.append("\(file.name):\(call.line): String(format: \"\(literal)\")")
                }
            }
        }
        #expect(violations.isEmpty, "Format strings with hardcoded words/units: \(violations)")
    }

    @Test("Unit suffixes are not concatenated onto numbers as bare literals")
    func noBareUnitLiterals() throws {
        // `"\(x)g"`, `"\(x) kg"`, `+ "ml"` etc. outside a localized lookup.
        let unitPattern = try Regex(#"\\\([^"]*\)\s?(?:kg|lbs?|g|ml|oz|kcal|min|mins|sec|s|h|hrs?)\b"#)
        var violations: [String] = []
        for file in try SourceAudit.uiFiles() {
            for (i, line) in file.text.components(separatedBy: .newlines).enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("//") { continue }
                for match in line.matches(of: unitPattern) {
                    let literalStart = line[..<match.range.lowerBound].lastIndex(of: "\"")
                    // Only flag when the match sits inside a string literal.
                    guard literalStart != nil, line[match.range.upperBound...].contains("\"") else { continue }
                    violations.append("\(file.name):\(i + 1): \(trimmed)")
                }
            }
        }
        #expect(violations.isEmpty, "Hardcoded unit suffixes: \(violations)")
    }

    // MARK: - Remaining literal-specific checks

    @Test("navigationTitle / prompt / alert literals are keys with bundle: .module")
    func titlesAndPrompts() throws {
        var violations: [String] = []
        for file in try SourceAudit.uiFiles() {
            for call in SourceAudit.calls(named: ["navigationTitle", "searchable", "alert", "confirmationDialog"], in: file.text) {
                let args = call.arguments
                if args.contains("bundle: .module") { continue }
                if let lit = SourceAudit.firstLiteralArgument(call), Self.containsWords(lit) {
                    violations.append("\(file.name):\(call.line): \(call.name)(\"\(lit)\")")
                }
                // prompt: "…"
                if let range = args.range(of: #"prompt:\s*"([^"]+)""#, options: .regularExpression),
                   Self.containsWords(String(args[range])) {
                    violations.append("\(file.name):\(call.line): prompt in \(call.name)")
                }
            }
        }
        #expect(violations.isEmpty, "Hardcoded titles/prompts: \(violations)")
    }
}
