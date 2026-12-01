import XCTest

/// End-to-end coverage of every mode the app can start in.
///
/// Deliberately few tests doing many steps, rather than many tests each paying
/// the ~4 s cost of a cold launch. Each one declares the state it needs through
/// launch arguments, so nothing depends on what the simulator happened to
/// contain — that is the difference between an E2E suite and a flaky one.
///
/// Assertions query accessibility identifiers, never visible text: the Hebrew
/// copy is still being revised, and a test that asserts on wording breaks every
/// time a word improves.
@MainActor
final class WellnessE2ETests: XCTestCase {

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    // MARK: - Launching

    /// - Parameters:
    ///   - reset: wipe profile, data and chosen path first.
    ///   - seed: populate the demo dataset.
    @discardableResult
    private func launch(
        reset: Bool = true, seed: Bool = false
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        if reset { app.launchArguments.append("--reset-state") }
        // The minimal seed, not --demo-seed: the demo dataset writes months of
        // history a row at a time and takes minutes in a debug build, which
        // makes a test slow and, worse, timing-dependent.
        if seed { app.launchArguments.append("--seed-minimal") }
        app.launch()
        return app
    }

    private func waitFor(
        _ element: XCUIElement, _ message: String, timeout: TimeInterval = 15
    ) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), message)
    }

    /// Polls rather than using `expectation(for:evaluatedWith:)`, which captures
    /// the test case and trips Swift 6's Sendable checking.
    private func waitForDisappearance(
        _ element: XCUIElement, _ message: String, timeout: TimeInterval = 10
    ) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if !element.exists { return }
            usleep(200_000)
        }
        XCTAssertFalse(element.exists, message)
    }

    /// Type-agnostic lookup by identifier.
    ///
    /// SwiftUI maps `List`, `NavigationLink` and `Label` onto different XCUI
    /// element types depending on context — a List is a table here and a
    /// collection view there — so querying `app.buttons[...]` or
    /// `app.otherElements[...]` is guessing. Searching all descendants is not.
    private func el(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    // MARK: - 1. First run, no seeding

    /// A brand-new install goes straight to onboarding.
    func testFirstRunOpensOnboarding() {
        let app = launch()
        // Onboarding is the only screen with a step progress bar.
        XCTAssertTrue(app.progressIndicators.firstMatch.waitForExistence(timeout: 10),
                      "first run did not open onboarding")
        XCTAssertFalse(app.tabBars.firstMatch.exists, "shell shown before onboarding")
    }

    // MARK: - 2. Seeded run

    /// The seeded path: with data present the app skips straight into the shell
    /// rather than any onboarding, and the tab bar is the proof.
    func testSeededLaunchOpensPopulatedApp() {
        let app = launch(reset: true, seed: true)

        // Demo seeding writes a profile, which sends RootView to AppShell.
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 30),
                      "seeded launch did not reach the app shell")
        XCTAssertGreaterThanOrEqual(tabBar.buttons.count, 4,
                                    "expected the full tab bar after seeding")
    }
}
