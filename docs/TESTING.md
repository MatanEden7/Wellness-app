# Testing

How the test suite is built, what each layer is for, and the rules every test follows.
The Flutter-era version of this document is in `docs/archive/TESTING_FLUTTER.md`.

## Commands

One entry point, used locally and by CI:

```bash
tools/test.sh fast       # swift test — the whole package suite, ~15 s (902 tests)
tools/test.sh release    # persistence, stores, services suites built -c release (see below)
tools/test.sh full       # fast, then release
tools/test.sh coverage   # fast suite with coverage (every test bundle merged), then the per-module gate
tools/test.sh tz         # fast suite again under UTC+14 and UTC-8
tools/test.sh e2e        # XCUITest on the iPhone 17 simulator (~90 s)
```

Filter to one area with plain SwiftPM: `cd Packages/WellnessKit && swift test --filter MealFeatureStore`.

## Layers

| # | Layer | Where | Runs on | Answers |
|---|---|---|---|---|
| 0 | Hygiene | `Tests/TestHygieneTests` | host | do the tests themselves follow the rules below? |
| 1 | Unit | `WellnessDomainTests`, `WellnessCatalogTests`, `WellnessSyncTests`, `WellnessTrainerTests` | host | is the pure logic right? |
| 2 | Contract | `WellnessPersistenceTests/Contract` | host | does every store protocol method behave the same on SwiftData and on the in-memory double? |
| 3 | Integration | `WellnessPersistenceTests`, `WellnessStoresTests`, `WellnessServicesTests` | host | do stores and services work against real (in-memory) SwiftData, with fakes only at system edges? |
| 4 | Golden | `WellnessGoldenTests` | host | did a generator, a target or a unit conversion change without anyone meaning it to? |
| 5 | Audit | `WellnessUITests/Audit` | host | is every user-visible string localized, in both languages, with matching format specifiers? |
| 6 | Render | `WellnessUITests/Render` | host | does every screen build its body — every route, Hebrew RTL and English LTR, empty and populated — without crashing? |
| 7 | End-to-end | `UITests/` (Xcode target `WellnessAppUITests`) | iOS Simulator | does the assembled app start in every mode and walk its main paths? |

Layers 0–6 are one `swift test` run on the macOS host: no simulator, no network.
Layers 2–3 run a second time from an optimised build (`tools/test.sh release`, below).
Layer 7 is nightly and on demand. About 10 of the 15 seconds are the render suite, which
runs serialized on the main actor; `swift test --skip ScreenRenderTests` is the ~5 s inner loop.

What each layer does **not** do matters as much:

- Render tests prove a screen can be built with real stores; they assert nothing about what
  it shows. Behaviour belongs in a store test (layer 3) or an E2E test (layer 7).
- Audit tests read source text. They catch a missing key, not a wrong translation.
- The in-memory doubles are trusted **only** because the contract suite pins them to
  SwiftData. Nothing else may be tested on a double.

## Layout

```
Packages/WellnessKit/Tests/
  WellnessTestSupport/        library target, not a test target — shared by all of the below
    TestClock.swift           settable clock: `clock.now`, `clock.advance(by:)`, `clock.read`
    TestDates.swift           `at(2026, 3, 10, 8, 0)`, `dateInt`, `TestZones`, `referenceNow`
    Fixtures.swift            `Fixture.profile()`, `.food()`, `.meal()`, `.session()`, … with defaults
    StoreHarness.swift        in-memory SwiftData + feature stores wired to one TestClock
    StoreBackend.swift        `.swiftData` / `.inMemory` — the contract suite's argument
    StoreSet+Services.swift   `backupService(prefs:)`, `demoSeedService(prefs:)` over a StoreSet
    FailingStores.swift       fault injection: `FailingStores` (always throws), `FlakyStores` (on a switch)
    TestDefaults.swift        an isolated `UserDefaults` suite per test
    Eventually.swift          `await eventually { condition }` — polling, never a fixed sleep
    RecordingNotificationCenter.swift   fake for the notification-center seam
  TestHygieneTests/           layer 0
  WellnessDomainTests/        one file per production type: SetupEngineTests, ProfileFitTests, …
  WellnessCatalogTests/
  WellnessPersistenceTests/
    Contract/                 one file per store protocol, parameterized over StoreBackend
    SwiftDataStoreTests.swift SwiftData-only behaviour: tombstones, purge, schema, on-disk reopen
  WellnessStoresTests/        one file per feature store
  WellnessServicesTests/      one file per service
  WellnessSyncTests/          one file per sync type
  WellnessTrainerTests/       one file per trainer type
  WellnessGoldenTests/
    Corpus/                   the golden JSON (was parity/golden)
  (a helper specific to one target lives in that target's `<Target>TestSupport.swift`)
  WellnessUITests/
    Audit/  Logic/  Render/
UITests/                      XCUITest
tools/test.sh                 the entry point above
tools/coverage/               export.py (merge every bundle) + check.py + floors.json (the coverage gate)
```

**A test lives in the file named after the production type it exercises**, in the test
target of the module that type lives in. There are no `…FixesTests` files: a regression
test for `MealFeatureStore` goes in `MealFeatureStoreTests.swift` and carries its issue id
in its display name (`"CAL-2: completing one occurrence leaves the others planned"`).

## Rules

Enforced by `TestHygieneTests`, which scans the test sources. A line may opt out with
`// hygiene:allow(<rule>) <reason>`; the reason is mandatory (an allow without one, or for an
unknown rule, is itself a violation). A rule's own exemptions are in `HygieneScanner.swift`:
`Eventually.swift` may sleep, `Contract/` and `WellnessTestSupport/` may build the doubles, and
`WellnessTestSupport/` and `Audit/SourceAudit.swift` (a lexer, not a test) may `guard … return`.
The scanner's own directory and the golden `Corpus/` are not scanned.

| Rule id | Banned in `Tests/` | Use instead |
|---|---|---|
| `wall-clock` | `Date()`, `Date.now`, `.now` as a `Date` | `at(…)`, `TestClock` |
| `ambient-calendar` | `Calendar.current`, `TimeZone.current`, `Locale.current`, `.autoupdatingCurrent` | `Calendar.wellnessGregorian`, `at(…, zone:)`, `TestZones` |
| `shared-defaults` | `UserDefaults.standard`, `Preferences()` with no arguments | `TestDefaults.make()` |
| `fixed-sleep` | `Task.sleep`, `sleep(`, `usleep(` | `eventually { … }`, an injected debounce of zero |
| `double-outside-contract` | `InMemory…Store(` outside `Contract/` and `WellnessTestSupport/` | `StoreHarness` |
| `silent-pass` | `guard … else { return }` in a test file, however the condition wraps | `try #require(…)` |
| `xctest-in-package` | `import XCTest` in the package's tests | Swift Testing |

Not machine-checkable, still rules:

- **A date test names its time.** Anything day-dependent is checked at 08:00 and at 23:30.
  `tools/test.sh tz` reruns the suite in UTC+14 and UTC−8; a test that only passes in one
  zone is wrong.
- **See it red once.** Before a new test is kept, break the code (or the expectation) and
  watch it fail. A test that cannot fail is worse than no test — the suite has shipped
  several (`routes.count >= 20` on a literal array, a regex that matched 0 of 318 call sites).
- **No conditional expectations.** `if x { #expect(a) } else { #expect(b) }` means the test
  does not control its inputs. Fix the inputs.
- **One behaviour per test, named as a sentence.** Loops over cases become
  `@Test(arguments:)` so a failure names the case.
- **Fakes only at system edges**: the notification center, ActivityKit, WidgetKit reloads.
  Everything inside the package is the real thing.

## Release layer — `tools/test.sh release`

`swift test -c release -Xswiftc -enable-testing --filter 'WellnessPersistenceTests|WellnessStoresTests|WellnessServicesTests'`:
the suites that touch SwiftData, built optimised. Some SwiftData failures exist only under
`-O`. BR-3 was one: a `#Predicate<T> { $0.uid == … }` through a protocol requirement
crashed every save in the shipped app (`Couldn't find \SDFoodItem.<computed …>`) while the
Debug suite stayed green. `SwiftDataStoreRoundTripTests` takes every `SD*` table through
insert → update → delete → re-insert so each generic lookup runs here; with the BR-3 fix
reverted it traps.

- Cost: ~85 s cold, 80–140 s after a change in `WellnessPersistence` (optimised rebuild of
  everything above it), ~6 s warm. Too slow for `fast`; it runs in `full` and in CI.
- `-c release` builds every test target, so test code that uses a `#if DEBUG` symbol
  (`DebugLabel`) needs its own `#if DEBUG`.
- Rule for generic SwiftData code: never put a protocol requirement inside a `#Predicate`
  or `SortDescriptor` over a generic `T`. Take the concrete stored key path from the model
  (`UIDKeyed.uidKeyPath`) and build the predicate from it.

## Coverage gate

`tools/test.sh coverage` runs the suite with `--enable-code-coverage`, then
`tools/coverage/export.py` merges the raw profiles of every test bundle into one report,
and `tools/coverage/check.py` compares per-module line coverage against
`tools/coverage/floors.json`. It fails when a module drops below its floor, when a module
has no floor, or when the report holds no `Sources/` files. A failing test doesn't stop
the gate: the run reports the failure and the numbers, then exits non-zero. Floors only move up: raise one
in the same change that raises the coverage. CI runs the same command.

Each test target is its own `.xctest` bundle, and the file `swift test
--show-codecov-path` names covers only one of them. Until 2026-12-14 the gate read that
file, saw only `TestHygieneTests`, and passed without measuring anything. Never point the
gate at that file again. The coverage run is the fast layer. The release layer runs the
same tests built with `-O` to catch optimiser-only traps, and doesn't count for coverage.

### Floors waiting on a decision (**me**)

The first real measurement, on 2026-12-14, put three modules below the floors that had
been set against the broken report. They were below on the working branch too. None of
the floors has been lowered. Tests have since lifted two of the three over their floor:

| Module | Floor | First measured | Now | How |
|---|---|---|---|---|
| WellnessPersistence | 99 | 54.1 | 99.6 | `FrozenSchemaRoundTripTests`: every table through each frozen schema (V1–V4) and the migration, then the conversions' fallbacks |
| WellnessStores | 90 | 89.0 | 91.7 | `StoreFailurePathTests`: every feature store's error path, over `FlakyStores` |
| WellnessServices | 95 | 90.3 | 90.8 | still below: see the proposal below. Tests added for Tzameret relabelling, area highlights and photo display |

**Persistence: what was left wasn't `@Model` code.** The ~24 lines per frozen-schema
file were implicit closures in the hand-written conversions. Key-path maps such as
`tags.map(\.rawValue)` only run on a non-empty set. `?? .other` fallbacks only run
when a stored raw value is no longer a known case. The fixtures had empty sets and
valid values. The `vNConversions` tests fill every set and store unknown raw values,
so each fallback runs.

**Services: proposed exclusion (not applied).** `HealthKitSource` (183 lines) and
`StoreKitProClient` (123) call HealthKit and StoreKit directly. They run only on a
device, so no package test can reach them; the app's tests use `FakeHealthSource` and
`FakeProStoreClient` in their place. `tools/coverage/device_only.json` lists the two.
`check.py --exclude-device-only` leaves them out, and nothing passes that flag yet.
With it, Services measures 95.3 and the gate passes. To apply it, add the flag to the
`coverage)` line in `tools/test.sh`; CI follows. Without it, CI's coverage step stays
red until Services gains about 240 covered lines. The rest of what's uncovered is
mostly other live-system adapters: the live notification centre, `URLSession`, the app
support folder.

Decision for the user: apply the exclusion, lower the Services floor to 90, or leave the
gate red.

Coverage is a floor, not a goal. It answers "did someone delete the tests for this
module", nothing more.

## Timing tests

A test that asserts "fast enough" uses `TimingBudget` (WellnessTestSupport), never a
single `ContinuousClock` reading against a fixed number:

- **Median of several runs** (`TimingBudget.median(runs:)`), so one slow sample on a
  busy machine doesn't fail the run.
- **The regression signal is relative where it can be.** `TimingBudget.versus` times
  the work and a baseline operation back to back in each round and keeps the median
  ratio, which load affects equally. Food search bounds its keystrokes against a plain
  scan of the same catalog.
- **Absolute bounds only catch pathologies** and go through `TimingBudget.budget(_:)`.
  That is ×1 in fast, ×5 under coverage (`tools/test.sh coverage` sets
  `WELLNESS_COVERAGE=1`; `LLVM_PROFILE_FILE` counts too), and `WELLNESS_TIMING_SCALE=<n>`
  overrides it for a slow machine.

`eventually(timeout:)` is not a timing test: it waits for a condition, and its default
timeout is generous on purpose.

Measured on 2026-12-14, 10 runs of the food-search test, coverage build, 20 busy loops on
10 cores: the old single-reading 60 ms bound failed 10 of 10; the new test failed 0 of 10. Without
load, three fast runs measured search at 4.1–4.3× the plain scan (limit 8).

## Golden corpus

`Tests/WellnessGoldenTests/Corpus/*.json` is a frozen snapshot of domain output. Every
file in the directory is replayed by a test — a file nothing replays is deleted, not kept
"for reference".

Regenerate after an intentional domain change, then review the JSON diff:

```bash
cd Packages/WellnessKit
WELLNESS_REGEN_GOLDEN=1 swift test --filter regenerateGoldenCorpus
git diff --stat Tests/WellnessGoldenTests/Corpus
```

Regenerating is how a behaviour change becomes deliberate.

## Render tests

`RenderHarness` hosts a view in an off-screen `NSHostingView` with real feature stores on
in-memory SwiftData and a fixed clock, and forces a layout pass. `ScreenRenderTests`
does that for every `AppRoute`, every sheet and the trainer screens, in Hebrew
right-to-left and English left-to-right, with an empty and a populated dataset.

Adding an `AppRoute` case fails to compile in `RenderRoutes.swift` until the new route is
handled there, and it must then be listed in `RenderRoutes.all`. A screen that cannot be hosted
is listed in `RenderRoutes.unhostable` with the reason, and a screen that traps on valid data in
`RenderRoutes.knownCrashes` — never silently skipped; `ScreenRenderTests` pins both tables, so
a newly unhostable screen is a visible decision.

Both tables are empty today. The workout-session screen is hosted because its rest alert
takes its `NotificationScheduler` from the environment (`\.restNotificationScheduler`), and the
harness supplies one over `RecordingNotificationCenter` — the system center traps in a process
with no app bundle.

A missing `@Environment` object is a fatal error, not a failed expectation: it kills the whole
`swift test` process with `No Observable object of type … found`. While adding screens, run
`swift test --filter ScreenRenderTests` on its own.

## App build

```bash
xcodebuild -project WellnessApp.xcodeproj -scheme WellnessApp \
  -destination 'generic/platform=iOS Simulator' build
```

Keep the warning count at zero; a Swift 6 concurrency warning is a future error.

## CI — `.github/workflows/swift.yml`

| Job | When | What |
|---|---|---|
| WellnessKit tests | every push / PR | `tools/test.sh coverage`, then `tools/test.sh tz`, then `tools/test.sh release` |
| App + widget build | every push / PR | `xcodebuild … build` (unsigned) |
| E2E (XCUITest) | nightly + manual | `tools/test.sh e2e`; the result bundle is uploaded on failure |

## End-to-end (XCUITest) — `UITests/`

Seven tests covering every mode the app can start in, seeded and unseeded.
Deliberately few tests doing many steps: each cold launch costs ~5 s.

| # | Test | Covers |
|---|---|---|
| 1 | `testFirstRunOffersAllThreeModes` | unseeded first run; chooser offers solo / coached / trainer; trainer reaches the roster |
| 2 | `testSoloPathReachesOnboarding` | solo path enters onboarding and leaves the chooser |
| 3 | `testCoachedPathValidatesInviteCode` | code entry; continue disabled at 3 chars, enabled at 6 |
| 4 | `testTrainerDrillDownReachesRealLoggedData` | Maya's off-plan meals are surfaced separately; Dana's plan → logged workout → logged meal |
| 5 | `testPeriodFilterSwitchesBetweenListAndCharts` | day = list, week/month = charts; no upcoming rows under a past-facing window |
| 6 | `testInviteProducesACodeAndCanRegenerate` | invite screen, well-formed code, regenerate |
| 7 | `testSeededLaunchOpensPopulatedApp` | seeded launch skips onboarding and opens the tab bar |

On demand, not in CI: `ScreenshotTourTests` (PNG of every screen) and
`AccessibilityAuditTests` (Apple's accessibility audit on every screen; prints
`A11Y <screen> | <type> | <element> | <issue>`; needs the tour's seeded data). Run with
`-only-testing:WellnessAppUITests/AccessibilityAuditTests`.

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

### Known gap

The solo core loop — log a meal, run a workout session, log sleep, add a calendar event —
has no E2E test. Layers 3 and 6 cover the stores and prove the screens build; nothing
drives those screens. Closing it needs accessibility identifiers on those screens and an
attended simulator session, and is tracked in `docs/ROADMAP.md` (Parked: E2E for the solo core loop).

Screens that only do something after a tap stay thin under the render suite for the same
reason: `OnboardingScreen` (20%), `EventSchedulingSheet` (22%), `ExercisePickerSheet` (22%).
