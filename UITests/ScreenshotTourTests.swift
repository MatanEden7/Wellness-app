import XCTest

/// Screenshot tour: every page, sheet, add menu and long-press menu, saved as PNGs
/// for a visual review (bugs, RTL, clipping, alignment). Not part of CI — run it on
/// demand:
///
///     TEST_RUNNER_SCREENSHOT_DIR=/path/to/dir xcodebuild test ... \
///         -only-testing:WellnessAppUITests/ScreenshotTourTests
///
/// `testA_Seed` fills the simulator with the demo dataset once (slow); the other
/// tests reuse that data and open each screen with the DEBUG `--tour` argument.
@MainActor
final class ScreenshotTourTests: XCTestCase {
    private var directory: URL {
        let path = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] ?? NSTemporaryDirectory()
        return URL(fileURLWithPath: path)
    }

    private func save(_ name: String) {
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? png.write(to: directory.appendingPathComponent("\(name).png"))
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"] + extra
        app.launch()
        _ = app.tabBars.firstMatch.waitForExistence(timeout: 30)
        return app
    }

    /// Lets transitions and async loads finish before the shot.
    private func settle(_ seconds: TimeInterval = 1.5) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    func testA_Seed() {
        let app = launch(["--reset-state", "--demo-seed"])
        // The demo seed writes months of history; wait for the dashboard to fill.
        settle(90)
        save("00-dashboard-after-seed")
        app.terminate()
    }

    static let pages = [
        "dashboard", "calendar", "analytics", "settings", "settingsProfile",
        "settingsNotifications", "settingsBackup", "settingsLanguage", "settingsAppearance",
        "settingsAdvancedTheme", "settingsAbout", "settingsPrivacyPolicy", "settingsAccessibilityStatement", "settingsHealth",
        "meals", "mealNew", "mealEdit", "mealFoods", "mealTemplates", "mealTemplateNew",
        "mealTemplateEdit", "workouts", "workoutExercises", "workoutTemplates",
        "workoutTemplateNew", "workoutTemplateEdit", "workoutSession", "sleep",
    ]

    static let sheets = [
        "foodEditorNew", "foodSelector", "micronutrientsDay", "setEdit", "exercisePicker",
        "exerciseEditorNew", "workoutHistory", "exerciseProgressList", "eventSchedulingNew",
        "addSleepNew", "bodyWeightSheet", "barcodeScanner", "labelScan", "foodSearchOnline",
    ]

    func testB_Pages() {
        for (i, page) in Self.pages.enumerated() {
            let app = launch(["--tour", page])
            settle(2)
            save(String(format: "p%02d-%@", i, page))
            // Long pages: one more shot further down.
            let scroll = app.collectionViews.firstMatch.exists ? app.collectionViews.firstMatch : app.scrollViews.firstMatch
            if scroll.exists {
                scroll.swipeUp()
                settle(0.8)
                save(String(format: "p%02d-%@-scrolled", i, page))
            }
            app.terminate()
        }
    }

    func testC_Sheets() {
        for (i, sheet) in Self.sheets.enumerated() {
            let app = launch(["--tour", sheet])
            settle(2)
            save(String(format: "s%02d-%@", i, sheet))
            app.terminate()
        }
    }

    /// The floating "+" menu on each tab, and the long-press menu on a list row.
    func testD_Menus() {
        for (i, tab) in ["meals", "workouts", "sleep"].enumerated() {
            let app = launch(["--tour", tab])
            settle(2)
            let fab = app.descendants(matching: .any)["fab.add"].firstMatch
            if fab.waitForExistence(timeout: 5) {
                fab.tap()
                settle(1)
                save(String(format: "m%02d-%@-add-menu", i, tab))
                app.tap() // dismiss
                settle(0.5)
            }
            let rows = app.collectionViews.firstMatch.cells
            if rows.count > 2 {
                rows.element(boundBy: min(3, rows.count - 1)).press(forDuration: 1.0)
                settle(1)
                save(String(format: "m%02d-%@-long-press", i, tab))
            }
            app.terminate()
        }
    }
}
