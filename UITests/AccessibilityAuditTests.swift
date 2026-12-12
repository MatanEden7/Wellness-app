import XCTest

/// Apple's built-in accessibility audit (`performAccessibilityAudit`, the same checks
/// as Xcode's Accessibility Inspector) over every page and sheet of the screenshot
/// tour: missing labels, too-small hit areas, low contrast, clipped text, Dynamic
/// Type. Needs the demo data (run `ScreenshotTourTests/testA_Seed` once). Not in CI.
///
/// Each finding is printed as `A11Y <screen> | <type> | <element> | <description>`
/// and the test fails if any are left.
///
/// Left out on purpose:
/// - the contrast check: on iOS 26 it flags plain primary text on the system
///   background (e.g. the privacy policy paragraphs), so it can't be a gate;
/// - Apple's own navigation-bar buttons (Save / Cancel / Edit), which the app
///   doesn't draw and can't resize.
@MainActor
final class AccessibilityAuditTests: XCTestCase {
    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"] + extra
        app.launch()
        _ = app.tabBars.firstMatch.waitForExistence(timeout: 30)
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        return app
    }

    private func audit(_ screen: String, _ app: XCUIApplication, into found: inout [String]) {
        var issues: [String] = []
        do {
            try app.performAccessibilityAudit(for: .all.subtracting(.contrast)) { issue in
                if let el = issue.element, el.elementType == .button,
                   app.navigationBars.buttons[el.label].exists {
                    return true   // system bar button
                }
                let element = issue.element.map { "\($0.elementType.rawValue) '\($0.label)' id=\($0.identifier)" } ?? "-"
                issues.append("A11Y \(screen) | \(issue.auditType) | \(element) | \(issue.compactDescription)")
                return true   // recorded here, reported together below
            }
        } catch {
            issues.append("A11Y \(screen) | audit failed | \(error)")
        }
        issues.forEach { print($0) }
        found += issues
    }

    func testAuditPagesAndSheets() {
        var found: [String] = []
        for page in ScreenshotTourTests.pages {
            let app = launch(["--tour", page])
            audit(page, app, into: &found)
            app.terminate()
        }
        for sheet in ScreenshotTourTests.sheets {
            let app = launch(["--tour", sheet])
            audit(sheet, app, into: &found)
            app.terminate()
        }
        XCTAssertTrue(found.isEmpty, "\(found.count) accessibility findings:\n" + found.joined(separator: "\n"))
    }
}
