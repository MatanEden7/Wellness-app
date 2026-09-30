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
    ///   - startPath: skip the chooser and land on a path.
    @discardableResult
    private func launch(
        reset: Bool = true, seed: Bool = false, startPath: String? = nil
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        if reset { app.launchArguments.append("--reset-state") }
        // The minimal seed, not --demo-seed: the demo dataset writes months of
        // history a row at a time and takes minutes in a debug build, which
        // makes a test slow and, worse, timing-dependent.
        if seed { app.launchArguments.append("--seed-minimal") }
        if let startPath {
            app.launchArguments += ["--start-path", startPath]
        }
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

    /// First element whose identifier starts with a prefix — rows carry
    /// generated ids, so tests match on kind instead.
    private func firstElement(
        _ app: XCUIApplication, startingWith prefix: String
    ) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix))
            .firstMatch
    }

    /// Scrolls until an element renders, or the list stops moving.
    ///
    /// SwiftUI `List` is lazy: a row below the fold does not exist in the
    /// accessibility tree at all, so `exists` is false until it is scrolled
    /// into view. Asserting without scrolling tests the viewport, not the app.
    ///
    /// Stops early once scrolling stops changing what is on screen, so a
    /// missing element fails fast with a useful message instead of burning a
    /// fixed swipe budget at the bottom of the list.
    @discardableResult
    private func scrollTo(
        _ app: XCUIApplication, _ identifier: String, maxSwipes: Int = 20
    ) -> XCUIElement {
        scrollUntil(app, maxSwipes: maxSwipes) { el(app, identifier) }
    }

    /// As `scrollTo`, for rows whose full identifier is not known up front.
    @discardableResult
    private func scrollToPrefix(
        _ app: XCUIApplication, _ prefix: String, maxSwipes: Int = 20
    ) -> XCUIElement {
        scrollUntil(app, maxSwipes: maxSwipes) { firstElement(app, startingWith: prefix) }
    }

    private func scrollUntil(
        _ app: XCUIApplication, maxSwipes: Int, _ find: () -> XCUIElement
    ) -> XCUIElement {
        // Deliberately a plain bounded loop. An earlier version tried to stop
        // early when the screen stopped changing, fingerprinting the first few
        // static texts — but those are the navigation bar's, which do not
        // change while the list scrolls, so it always bailed after one swipe.
        // A brief settle first: returning from a pushed screen re-renders the
        // list, and swiping into a half-drawn list scrolls an unpredictable
        // distance.
        _ = app.staticTexts.firstMatch.waitForExistence(timeout: 3)
        var element = find()
        for _ in 0..<maxSwipes {
            if element.exists { return element }
            app.swipeUp()
            element = find()
        }
        return element
    }

    /// Selects all text in a field and deletes it.
    private func clearCurrentText(_ field: XCUIElement) {
        guard let current = field.value as? String, !current.isEmpty else { return }
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
    }

    /// Taps the system back button.
    ///
    /// Not `navigationBars.buttons.element(boundBy: 0)`: index 0 is whatever
    /// the toolbar puts first, which on the roster is the invite button, not
    /// back. The system back button always carries the `BackButton`
    /// identifier — the same lesson as the RTL segmented control.
    private func goBack(_ app: XCUIApplication) {
        let back = app.navigationBars.buttons["BackButton"]
        if back.waitForExistence(timeout: 5) {
            back.tap()
        } else {
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
    }

    /// Waits for the roster to have actually rendered clients.
    ///
    /// Asserts on a client row rather than the list container: a container can
    /// exist while empty, and "the roster appeared" is not the same claim as
    /// "the roster has clients in it".
    private func waitForRoster(_ app: XCUIApplication) {
        waitFor(firstElement(app, startingWith: "roster.client."),
                "roster rendered no clients", timeout: 20)
    }

    // MARK: - 1. First run, no seeding

    /// The unseeded path: a brand-new install must offer the choice, and each
    /// option must lead somewhere real.
    func testFirstRunOffersAllThreeModes() {
        let app = launch()

        waitFor(el(app, "startPath.solo"), "solo option missing on first run")
        XCTAssertTrue(el(app, "startPath.coached").exists, "coached option missing")
        XCTAssertTrue(el(app, "startPath.trainer").exists, "trainer option missing")

        // Trainer leads to the roster.
        el(app, "startPath.trainer").tap()
        waitForRoster(app)
    }

    // MARK: - 2. Solo mode, no seeding

    /// Solo is the path that must survive everything else: it is the app as it
    /// shipped before any of this.
    func testSoloPathReachesOnboarding() {
        let app = launch()

        waitFor(el(app, "startPath.solo"), "solo option missing")
        el(app, "startPath.solo").tap()

        // Onboarding is the only screen with a step progress bar. Not
        // `buttons.element(boundBy: 0)`: the chooser has buttons too, so that
        // exists before the tap and the assertion could never fail.
        let progressed = app.progressIndicators.firstMatch.waitForExistence(timeout: 10)
        XCTAssertTrue(progressed, "solo path did not reach onboarding")
        XCTAssertFalse(el(app, "startPath.solo").exists,
                       "still on the chooser after picking solo")
    }

    // MARK: - 3. Coached mode, no seeding

    func testCoachedPathValidatesInviteCode() {
        let app = launch(startPath: "coached")

        let field = el(app, "join.code")
        waitFor(field, "join code field missing")

        // Too short: continue stays disabled.
        field.tap()
        field.typeText("ABC")
        XCTAssertFalse(el(app, "join.continue").isEnabled,
                       "continue enabled on a 3-character code")

        // A full code enables it.
        field.typeText("123")
        XCTAssertTrue(el(app, "join.continue").isEnabled,
                      "continue still disabled on a valid 6-character code")

        // Confusable folding is actually exercised: "OIL123" contains no valid
        // digit where O, I and L sit, and only validates because they fold to
        // 0, 1 and 1. Typing "ABC123" again would prove nothing.
        field.tap()
        clearCurrentText(field)
        field.typeText("OIL123")
        XCTAssertTrue(el(app, "join.continue").isEnabled,
                      "confusable characters (O, I, L) were not folded")

        // And a code that is the right length but cannot fold into the alphabet
        // stays rejected, so the enabled state above is not simply "6 chars".
        clearCurrentText(field)
        field.typeText("ABC12!")
        XCTAssertFalse(el(app, "join.continue").isEnabled,
                       "an out-of-alphabet character was accepted")
    }

    // MARK: - 4. Trainer mode: roster through to a logged meal

    /// One pass through the whole trainer drill-down, since each level only
    /// exists to reach the next.
    func testTrainerDrillDownReachesRealLoggedData() {
        let app = launch(startPath: "trainer")
        waitForRoster(app)

        // Maya first, for the assertion the product exists to make: she trains
        // at 90%+ and eats off-plan, and those meals must be shown separately
        // from the plan rather than folded into it.
        el(app, "roster.client.sample-2").tap()
        waitFor(scrollToPrefix(app, "client.row.meal.offPlan.sample-2-off-"),
                "Maya's off-plan meals are not surfaced")
        goBack(app)
        waitForRoster(app)

        // Dana for the drill-down itself: she completes everything assigned, so
        // a logged workout and meal exist in any window. Picking a client whose
        // content depends on the day's random compliance would make this test
        // pass or fail by calendar.
        el(app, "roster.client.sample-4").tap()

        // Her plan: three workouts a week, four meals a day.
        let plan = el(app, "client.plan")
        waitFor(plan, "client plan link missing")
        plan.tap()
        waitFor(el(app, "plan.list"), "plan screen did not open")
        goBack(app)

        // A logged workout, with its exercises, sets, reps and weights.
        // Rows carry `client.row.<kind>.<status>.<item id>`, so the id of the
        // first found row addresses exactly one of them.
        let workoutRow = scrollToPrefix(app, "client.row.workout.completed.")
        waitFor(workoutRow, "no completed workout row to open")
        let workoutId = workoutRow.identifier
        XCTAssertTrue(workoutId.hasPrefix("client.row.workout.completed.sample-4-w-"),
                      "row identifier is not unique to its item: \(workoutId)")
        workoutRow.tap()
        waitFor(el(app, "workout.detail"), "workout detail did not open")
        XCTAssertGreaterThan(app.staticTexts.count, 5, "workout detail looks empty")
        goBack(app)

        // A logged meal, with its foods and macro totals.
        let mealRow = scrollToPrefix(app, "client.row.meal.completed.")
        waitFor(mealRow, "no meal row to open")
        XCTAssertTrue(mealRow.identifier.hasPrefix("client.row.meal.completed.sample-4-m-"),
                      "row identifier is not unique to its item: \(mealRow.identifier)")
        mealRow.tap()
        waitFor(el(app, "meal.detail"), "meal detail did not open")
        XCTAssertGreaterThan(app.staticTexts.count, 5, "meal detail looks empty")
    }

    // MARK: - 5. Period filter drives the view

    /// The rule that a day is a list and anything longer is charts, plus the
    /// rule that future work disappears under a past-facing window.
    func testPeriodFilterSwitchesBetweenListAndCharts() {
        let app = launch(startPath: "trainer")

        waitForRoster(app)
        el(app, "roster.client.sample-4").tap()

        waitFor(el(app, "client.range.day"), "period control missing")

        // Default is week, so charts are showing.
        XCTAssertTrue(el(app, "client.charts").waitForExistence(timeout: 15),
                      "charts missing on the default week period")

        // Day: a single column is a table pretending to be a graph, so the
        // charts go away and the list stands alone.
        //
        // Selected by identifier, not index: the app runs right-to-left in
        // Hebrew, so index 0 is the *last* option visually and an index-based
        // tap silently picks the wrong period.
        el(app, "client.range.day").tap()
        waitForDisappearance(el(app, "client.charts"),
                             "charts still showing for a single-day period")

        // Back to month: charts return.
        el(app, "client.range.month").tap()
        XCTAssertTrue(el(app, "client.charts").waitForExistence(timeout: 15),
                      "charts did not come back for a month period")

        // And no future work is listed under a past-facing window. A period
        // filter that quietly keeps upcoming rows is not a period filter — the
        // fix for that regressed once already, so it is pinned here too.
        //
        // The list is lazy, so a bare `.exists` on a row below the fold is false
        // whether or not the row is there. Scroll the whole list first, and
        // prove the scroll worked by reaching a row that must exist.
        XCTAssertTrue(scrollToPrefix(app, "client.row.").exists,
                      "the month list rendered no rows at all")
        for _ in 0..<40 { app.swipeUp() }   // upcoming is the last section
        XCTAssertFalse(firstElement(app, startingWith: "client.row.workout.upcoming").exists,
                       "upcoming work shown under a past-facing period")
        XCTAssertFalse(firstElement(app, startingWith: "client.row.meal.upcoming").exists,
                       "upcoming meals shown under a past-facing period")
    }

    // MARK: - 6. Invite generation

    func testInviteProducesACodeAndCanRegenerate() {
        let app = launch(startPath: "trainer")

        waitForRoster(app)
        el(app, "roster.invite").tap()

        // The code sits below the capability list, so it has to be scrolled to.
        let code = scrollTo(app, "invite.code")
        waitFor(code, "invite code missing")

        let first = code.label
        XCTAssertEqual(first.count, 7, "expected a formatted ABC-123 code, got \(first)")

        scrollTo(app, "invite.regenerate").tap()
        // A regenerated code is still well-formed; it being different is
        // overwhelmingly likely but not guaranteed, so shape is what is asserted.
        XCTAssertEqual(el(app, "invite.code").label.count, 7,
                       "regenerated code is malformed")
    }

    // MARK: - 7. Seeded run

    /// The seeded path: with data present the app skips straight into the shell
    /// rather than any onboarding, and the tab bar is the proof.
    func testSeededLaunchOpensPopulatedApp() {
        let app = launch(reset: true, seed: true, startPath: "solo")

        // Demo seeding writes a profile, which sends RootView to AppShell.
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 30),
                      "seeded launch did not reach the app shell")
        XCTAssertGreaterThanOrEqual(tabBar.buttons.count, 4,
                                    "expected the full tab bar after seeding")

        // And the chooser is not in the way.
        XCTAssertFalse(el(app, "startPath.solo").exists,
                       "chooser shown despite seeded data")
    }
}
