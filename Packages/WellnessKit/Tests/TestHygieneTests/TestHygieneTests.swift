import Foundation
import Testing

/// Layer 0: do the tests follow the rules in `docs/TESTING.md`? The scan reads the
/// test sources from disk (located through `#filePath`), so a violation anywhere under
/// `Tests/` fails here with `path:line: text`. A line opts out with
/// `// hygiene:allow(<rule>) <reason>`; the reason is mandatory.
@Suite("Test hygiene")
struct TestHygieneTests {
    /// One scan shared by every test in the suite.
    private static let scan = Result { try HygieneScanner.scan() }

    @Test("No test source breaks the rule", arguments: HygieneRule.allCases)
    func rulesAreFollowed(rule: HygieneRule) throws {
        let violations = try Self.scan.get().violations.filter { $0.rule == rule.rawValue }
        #expect(violations.isEmpty, Comment(rawValue: "\(rule) violations:\n" + violations.map(\.description).joined(separator: "\n")))
    }

    @Test("Every hygiene:allow carries a reason and names a real rule")
    func allowsAreJustified() throws {
        let bad = try Self.scan.get().violations.filter { $0.rule.hasPrefix("allow-") }
        #expect(bad.isEmpty, Comment(rawValue: bad.map(\.description).joined(separator: "\n")))
    }

    // MARK: - The scan really ran

    @Test("The scan covers the whole Tests directory")
    func scanIsNotEmpty() throws {
        let files = try Self.scan.get().files
        #expect(files.count > 40, "scanned only \(files.count) files; the scanner is not finding the tests")
    }

    /// From the manifest; an unreadable manifest becomes one argument that fails below.
    static let targetDirectories: [String] = (try? HygieneScanner.expectedTargetDirectories()) ?? ["<Package.swift unreadable>"]

    @Test("Every test target and the support library contributed files", arguments: targetDirectories)
    func everyTargetIsScanned(directory: String) throws {
        let files = try Self.scan.get().files.filter { $0.hasPrefix(directory + "/") }
        #expect(!files.isEmpty, "no file under Tests/\(directory) was scanned")
    }

    @Test("The scanner skips only its own directory and the golden corpus")
    func skipsAreNarrow() throws {
        let files = try Self.scan.get().files
        #expect(!files.contains { $0.hasPrefix("TestHygieneTests/") })
        #expect(files.contains("WellnessTestSupport/Eventually.swift"), "exempt files are still scanned for the other rules")
    }

    // MARK: - Each rule matches the bad line and spares the good one

    struct Sample: Sendable, CustomTestStringConvertible {
        let rule: HygieneRule
        let line: String
        let matches: Bool
        var testDescription: String { "\(rule): \(matches ? "flags" : "spares") `\(line)`" }
    }

    static let samples: [Sample] = [
        // wall-clock
        Sample(rule: .wallClock, line: "let d = Date()", matches: true),
        Sample(rule: .wallClock, line: "let d = Date.now", matches: true),
        Sample(rule: .wallClock, line: "let c = TestClock(.now)", matches: true),
        Sample(rule: .wallClock, line: "store.add(at: .now)", matches: true),
        Sample(rule: .wallClock, line: "let d: Date = .now", matches: true),
        Sample(rule: .wallClock, line: "now: clock.now", matches: false),
        Sample(rule: .wallClock, line: "harness.clock.now = at(2026, 3, 10)", matches: false),
        Sample(rule: .wallClock, line: "let deadline = ContinuousClock().now", matches: false),
        Sample(rule: .wallClock, line: "let d = Date(timeIntervalSince1970: 0)", matches: false),
        Sample(rule: .wallClock, line: "makeStore(now: now)", matches: false),
        // ambient-calendar
        Sample(rule: .ambientCalendar, line: "let c = Calendar.current", matches: true),
        Sample(rule: .ambientCalendar, line: "let z = TimeZone.current", matches: true),
        Sample(rule: .ambientCalendar, line: "let l = Locale.current", matches: true),
        Sample(rule: .ambientCalendar, line: "let z = TimeZone.autoupdatingCurrent", matches: true),
        Sample(rule: .ambientCalendar, line: "let c = Calendar.wellnessGregorian", matches: false),
        Sample(rule: .ambientCalendar, line: "let l = Locale(identifier: \"he\")", matches: false),
        // shared-defaults
        Sample(rule: .sharedDefaults, line: "UserDefaults.standard.set(1, forKey: \"k\")", matches: true),
        Sample(rule: .sharedDefaults, line: "let p = Preferences()", matches: true),
        Sample(rule: .sharedDefaults, line: "let p = Preferences(defaults: TestDefaults.make())", matches: false),
        Sample(rule: .sharedDefaults, line: "let d = TestDefaults.make()", matches: false),
        // fixed-sleep
        Sample(rule: .fixedSleep, line: "try await Task.sleep(for: .seconds(1))", matches: true),
        Sample(rule: .fixedSleep, line: "usleep(1000)", matches: true),
        Sample(rule: .fixedSleep, line: "sleep(1)", matches: true),
        Sample(rule: .fixedSleep, line: "store.sleep(byId: id)", matches: false),
        Sample(rule: .fixedSleep, line: "let n = h.sleep.entries.count", matches: false),
        Sample(rule: .fixedSleep, line: "func sleepScoreIsClamped() {", matches: false),
        Sample(rule: .fixedSleep, line: "public static func sleep(id: String = \"sl1\") -> SleepEntry {", matches: false),
        // double-outside-contract
        Sample(rule: .doubleOutsideContract, line: "let s = InMemoryMealStore()", matches: true),
        Sample(rule: .doubleOutsideContract, line: "let s = InMemoryUserProfileStore()", matches: true),
        Sample(rule: .doubleOutsideContract, line: "let h = try StoreHarness()", matches: false),
        Sample(rule: .doubleOutsideContract, line: "case .inMemory:", matches: false),
        // xctest-in-package
        Sample(rule: .xctestInPackage, line: "import XCTest", matches: true),
        Sample(rule: .xctestInPackage, line: "import Testing", matches: false),
    ]

    @Test("A known-bad line matches its rule and a known-good one does not", arguments: samples)
    func ruleMatchesSample(sample: Sample) {
        let stripped = HygieneScanner.strippingComment(sample.line)
        #expect(HygieneScanner.matches(sample.rule, stripped) == sample.matches)
    }

    @Test("silent-pass sees a guard that only returns, however it wraps", arguments: [
        ("guard let x = y else { return }", true),
        ("guard let x = y else {\n    return\n}", true),
        ("guard let x = y,\n      x > 1\nelse { return }", true),
        ("guard let x = items.first(where: { $0 > 1 }) else { return }", true),
        ("guard let x = y else { return nil }", false),
        ("guard let x = try? foo() else { Issue.record(\"no\"); return }", false),
        ("guard let x = y else { throw E() }", false),
        ("let r = x ?? 1\nif a { b } else { return }", false),
    ])
    func silentPassParser(source: String, flagged: Bool) {
        #expect(!HygieneScanner.silentPassLines(in: source).isEmpty == flagged)
    }

    @Test("silent-pass reports the line of the guard")
    func silentPassLine() {
        #expect(HygieneScanner.silentPassLines(in: "let a = 1\nguard x\n  else { return }\n") == [2])
    }

    // MARK: - Comments and opt-outs

    @Test("A rule pattern inside a comment is not a violation")
    func commentsAreIgnored() {
        let source = "let a = 1 // never Date() here\n/// Locale.current is banned\nlet b = 2"
        #expect(HygieneScanner.violations(inSource: source, rawLines: source.components(separatedBy: "\n"), path: "X/Y.swift").isEmpty)
    }

    @Test("A // inside a string literal does not hide the rest of the line")
    func slashesInStringsAreKept() {
        let line = #"let url = "a//b"; let d = Date()"#
        #expect(HygieneScanner.violations(inSource: line, rawLines: [line], path: "X/Y.swift").map(\.rule) == ["wall-clock"])
    }

    @Test("hygiene:allow with a reason silences that rule on that line only")
    func allowWithReason() {
        let lines = [
            "let a = Date() // hygiene:allow(wall-clock) exercising the production default",
            "let b = Date()",
        ]
        let v = HygieneScanner.violations(inSource: lines.joined(separator: "\n"), rawLines: lines, path: "X/Y.swift")
        #expect(v.map(\.line) == [2])
    }

    @Test("hygiene:allow for a different rule does not silence this one")
    func allowIsPerRule() {
        let line = "let a = Date() // hygiene:allow(fixed-sleep) wrong rule"
        #expect(HygieneScanner.violations(inSource: line, rawLines: [line], path: "X/Y.swift").map(\.rule) == ["wall-clock"])
    }

    @Test("hygiene:allow without a reason is itself a violation and silences nothing")
    func allowWithoutReason() {
        let line = "let a = Date() // hygiene:allow(wall-clock)"
        let rules = HygieneScanner.violations(inSource: line, rawLines: [line], path: "X/Y.swift").map(\.rule)
        #expect(Set(rules) == ["allow-without-reason", "wall-clock"])
    }

    @Test("hygiene:allow naming an unknown rule is a violation")
    func allowUnknownRule() {
        let line = "let a = 1 // hygiene:allow(no-such-rule) because"
        #expect(HygieneScanner.violations(inSource: line, rawLines: [line], path: "X/Y.swift").map(\.rule) == ["allow-unknown-rule"])
    }

    @Test("Lines inside a triple-quoted sample are data, not code")
    func tripleQuotedSamplesAreSkipped() {
        let source = "let sample = \"\"\"\nlet d = Date()\n\"\"\"\nlet real = Date()"
        let v = HygieneScanner.violations(inSource: source, rawLines: source.components(separatedBy: "\n"), path: "X/Y.swift")
        #expect(v.map(\.line) == [4])
    }

    // MARK: - Exemptions

    @Test("Exempt paths are exempt from exactly their rule")
    func exemptions() {
        #expect(HygieneRule.fixedSleep.isExempt(path: "WellnessTestSupport/Eventually.swift"))
        #expect(!HygieneRule.fixedSleep.isExempt(path: "WellnessTestSupport/TestClock.swift"))
        #expect(HygieneRule.doubleOutsideContract.isExempt(path: "WellnessPersistenceTests/Contract/MealStoreContract.swift"))
        #expect(HygieneRule.doubleOutsideContract.isExempt(path: "WellnessTestSupport/StoreBackend.swift"))
        #expect(!HygieneRule.doubleOutsideContract.isExempt(path: "WellnessStoresTests/MealFeatureStoreTests.swift"))
        #expect(HygieneRule.silentPass.isExempt(path: "WellnessUITests/Audit/SourceAudit.swift"))
        #expect(!HygieneRule.silentPass.isExempt(path: "WellnessUITests/Audit/ScreenLocalizationTests.swift"))
        #expect(!HygieneRule.wallClock.isExempt(path: "WellnessTestSupport/TestClock.swift"))
    }
}
