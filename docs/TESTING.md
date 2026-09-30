# Testing

Two suites, plus CI. The Flutter-era version of this document is in
`docs/archive/TESTING_FLUTTER.md`.

| Suite | Where | Runs on | Time |
|---|---|---|---|
| Fast (Swift Testing) | `Packages/WellnessKit/Tests/` | macOS host, no simulator, no network | a few seconds |
| End-to-end (XCUITest) | `UITests/` | iOS Simulator | ~90 s |

## Fast suite — `swift test`

```bash
cd Packages/WellnessKit && swift test
```

Filter to one area:

```bash
swift test --filter WellnessStoresTests
swift test --filter "DataIntegrityTests"
```

| Target | Covers |
|---|---|
| `WellnessDomainTests` | SetupEngine targets and safety gates, workout/meal generators (English and Hebrew), ProfileFit diets and equipment, portion solver, RestTimer, WorkoutHistory, analytics helpers, FoodNutritionMath |
| `WellnessCatalogTests` | catalog integrity: unique ids and names, unit/equipment/loadClass consistency, muscles resolve in both languages, allergen tags |
| `ParityTests` | replays the golden corpus in `parity/golden/` against the Swift domain code |
| `WellnessPersistenceTests` | SwiftData store: content-only updates, tombstones before limits, date ranges, batched joins, sidecar cleanup, versioned schema, on-disk reopen, sync envelope |
| `WellnessStoresTests` | feature stores on **both** in-memory SwiftData and the in-memory doubles (parity), calendar occurrences, midnight rollover, week summaries |
| `WellnessServicesTests` | backup (validation, atomicity, full round-trip), preferences allowlist, notification expansion and scheduling rules, setup flags, content regeneration |
| `WellnessSyncTests` | cursor, merge resolver, dependency order, outbox, server-stamped clock |
| `WellnessTrainerTests` | trainer domain: ranges, series, adherence, coach changes, invites, capabilities |
| `WellnessUITests` | localization integrity (en/he parity, no hardcoded English, keys referenced exist), routing, onboarding and calendar logic |

### Rules

- **Fixed clock.** Every date-dependent test passes an explicit `now` (and time zone),
  typically checked at 08:00 and 23:30. A test that calls `Date()` is a flaky test.
- **Test the real store.** Store tests run against
  `WellnessContainer.create(inMemory: true)`. The in-memory doubles are only trusted
  where a parity test pins them to SwiftData (TST-1 in `docs/DEBUG.md`).
- **Golden corpus.** Regenerate it after an intentional domain change with
  `WELLNESS_REGEN_GOLDEN_DIR=$PWD/../../parity/golden swift test --filter regenerateGoldenCorpus`,
  then review the JSON diff. Regenerating is how a behaviour change becomes deliberate.

## App build

```bash
xcodebuild -project WellnessApp.xcodeproj -scheme WellnessApp \
  -destination 'generic/platform=iOS Simulator' build
```

Keep the warning count at zero; a Swift 6 concurrency warning is a future error.

## CI — `.github/workflows/swift.yml`

| Job | When | What |
|---|---|---|
| WellnessKit tests | every push / PR | `swift test` |
| App + widget build | every push / PR | `xcodebuild … build` (unsigned) |
| E2E (XCUITest) | nightly + manual | `xcodebuild … test` on an iPhone 17 simulator |

## End-to-end (XCUITest) — `UITests/`

Seven tests covering every mode the app can start in, seeded and unseeded.
Deliberately few tests doing many steps: each cold launch costs ~5 s, so the
suite is ~85 s in total rather than ~5 min.

```bash
xcodebuild test -project WellnessApp.xcodeproj -scheme WellnessApp \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:WellnessAppUITests
```

| # | Test | Covers |
|---|---|---|
| 1 | `testFirstRunOffersAllThreeModes` | unseeded first run; chooser offers solo / coached / trainer; trainer reaches the roster |
| 2 | `testSoloPathReachesOnboarding` | solo path enters onboarding and leaves the chooser |
| 3 | `testCoachedPathValidatesInviteCode` | code entry; continue disabled at 3 chars, enabled at 6 |
| 4 | `testTrainerDrillDownReachesRealLoggedData` | Maya's off-plan meals are surfaced separately; Dana's plan → logged workout → logged meal |
| 5 | `testPeriodFilterSwitchesBetweenListAndCharts` | day = list, week/month = charts; no upcoming rows under a past-facing window |
| 6 | `testInviteProducesACodeAndCanRegenerate` | invite screen, well-formed code, regenerate |
| 7 | `testSeededLaunchOpensPopulatedApp` | seeded launch skips onboarding and opens the tab bar |

### State control

Tests never depend on what the simulator happened to contain. `UITestSupport`
(DEBUG only) reads launch arguments:

| Argument | Effect |
|---|---|
| `--ui-testing` | required; gates everything below |
| `--reset-state` | clears the app's UserDefaults keys and deletes all persisted data |
| `--seed-minimal` | profile + one food + one logged meal. Fast and deterministic |
| `--demo-seed` | the full demo dataset. Minutes in a debug build — for manual use, not tests |
| `--start-path <solo\|coached\|trainer>` | skips the chooser |

### Conventions learned the hard way

- **Query accessibility identifiers, never visible text.** The app defaults to
  Hebrew and the copy is still being revised.
- **Identifiers go on the `NavigationLink` itself.** SwiftUI merges a link's
  children into one accessibility element and discards identifiers set inside
  the label or on a wrapping `Group`.
- **Never select segmented-control options by index.** The app runs
  right-to-left, so index 0 is the last option visually. Each segment carries
  its own identifier.
- **Scroll before asserting.** `List` is lazy: a row below the fold does not
  exist in the tree at all.
- **Do not disable animations globally.** It was tried; SwiftUI sheet
  presentation goes through the animation path.
- **Pick fixtures that do not depend on the calendar.** The drill-down uses the
  fully-compliant sample client, so a logged workout exists in any window.
