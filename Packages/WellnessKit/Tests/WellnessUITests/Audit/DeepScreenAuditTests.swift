import Foundation
import Testing

// The deny-list tests that used to live here (hardcoded nav titles, section headers,
// onboarding / settings / sleep / dashboard / analytics / workout-session / meal-editor
// literals, "every screen file exists") are gone: each was proven by mutation to be
// subsumed by a generic scan, see SourceCodeLocalizationTests (any user-visible literal,
// including `macroRow` labels), ScreenLocalizationTests (fallbacks, `ChartCard` titles,
// `mainScreensAreScanned` for the screen files) and the render suite.
@Suite("Deep screen audit")
struct DeepScreenAuditTests {

    @Test("No print() statements left in screen files")
    func noPrintStatements() throws {
        var found: [String] = []
        for file in try SourceAudit.uiFiles() {
            for call in SourceAudit.calls(named: ["print"], in: file.text) {
                found.append("\(file.name):\(call.line)")
            }
        }
        #expect(found.isEmpty, "print() calls in WellnessUI: \(found)")
    }

    @Test("The print scanner sees a call and ignores a comment and a string")
    func printScannerSelfCheck() {
        let sample = """
        print("a")
        // print("commented")
        let s = "print(not a call)"
        """
        #expect(SourceAudit.calls(named: ["print"], in: sample).map(\.line) == [1])
    }
}
