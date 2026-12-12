# Wellness App — Product Engineering Plan

Scope discipline: **same features, same goals** (meals, workouts, sleep, calendar,
local-first, Hebrew/English). Nothing here adds a feature area the app doesn't already
have (iCloud sync, Apple Health and the Watch moved in, see Epic P; barcode scanning
moved in as a planned feature, see Epic Q). Everything below either makes an
existing feature actually work end-to-end, or makes the existing UI more consistent and
usable. Verified against the current code, not against the original audit — several
things assumed broken are already fixed as of the last pass.

Each item has a priority (P0 = broken/missing in a way users will hit immediately, P1 =
degrades trust or usability, P2 = polish, P3 = groundwork/tech debt) and a rough size
(S/M/L). Priority is about user impact, not difficulty.

---

## Epic A — Close the loop on data users already trust the app with

The last pass fixed persistence, profile save/load, and export/import round-tripping.
These are the gaps that remain *around* those fixes.

**A1. Show the profile the user just spent 7 onboarding steps building.** — P0, M — **[DONE]**
`UserProfile` (sex, weight, goal, equipment, BMR, TDEE, calorie/macro targets) is
written once at onboarding and never displayed again — grep confirms the only two
reads of `userProfileServiceProvider` outside onboarding are the router's
setup-complete check and the dashboard's "reset all data" button. Add a Profile screen
(reachable from Settings) that shows the saved values and lets the user edit weight,
goal, activity level, and equipment — reusing `SetupEngineService.createUserProfile()`
to recompute BMR/TDEE/targets on save, the same formulas onboarding already uses.

**A2. Calendar events aren't in the backup.** — P1, S — **[DONE]**
Scheduled/recurring events live in `SharedPreferences` under `scheduled_events`,
entirely separate from `AppDatabase`. `ExportImportService` only reads from
`AppDatabase`, so a user's workout/meal/sleep schedule — including anything
onboarding generated — silently isn't in their export. Add it to the export payload
and restore it on import (bump export version to 1.2.0, tolerate its absence on
older imports the way 1.1.0 already tolerates missing meal templates).

**A3. Decide the product answer on stale nutrition, then implement it.** — P1, S
Editing a `FoodItem`'s macros doesn't touch existing `MealItem` snapshots. Right now
this reads as intentional (a logged meal keeps what it said at the time, like a
receipt). Make it explicit instead of ambiguous: add a small "X existing meals still
use the old values" notice on the food editor when saving a changed food, with a
button to recalculate. Don't auto-recalculate silently either way — that's the one
behavior that would surprise a user in either direction.

**A5. Device backup — DONE.** — was P0, now shipped
OS-level backup is wired on both platforms with a user-facing opt-out (Settings →
Data Management → Device Backup), plus iOS Files-app visibility. See ISSUES.md #3 for
the mechanism and why each platform needed a different approach. Remaining backup work
is A2 (calendar events missing from export) and the share-sheet/file-picker UX.

**A4. Data doesn't age out.** — P2, S — **[DONE]**
The JSON snapshot and the calendar's SharedPreferences list both grow forever — every
meal, set, and sleep entry ever logged stays in the file that's read and rewritten on
every app start. Not urgent at real-world usage volumes, but add a "Delete data older
than X" option in Settings before it becomes a slow cold start a year from now.

---

## Epic B — Finish the notification system

**B1. Verify the sleep-goal-reached notification on a real device.** — P0, S
Added last pass, compiles, but nothing has watched it actually fire — no automated
test can, since it needs `showImmediate()` to hit the real plugin. One manual check:
start a sleep timer, stop it past the goal hours, confirm the notification appears.
Since the #69 pass it should show **no action buttons** — it was attaching the sleep
category, so it offered "Start Sleep" and "Snooze 30m" on an alert saying the sleep
had just ended. Confirm that too while you're there.

**B2. Badge count is a documented no-op.** — P2, S — **[DONE]**
Turned out already resolved: `updateBadgeCount()` no longer exists in the code and no
settings copy references it — nothing dead to remove or wire.

**B3. Sound/vibration prefs need one more device check.** — P2, S
Fixed in code (per-combination Android channels, `presentSound` on iOS) but I only
verified via `flutter analyze` + unit tests, not by hearing/feeling a real
notification. Same category as B1 — quick manual pass, not a code question.
Scope grew with #69, so check three things now: (1) toggling sound off changes
reminders that were *already* scheduled, not just new ones; (2) the rest timer emits
an audible beep at the configured volume (it was silent — the player never had an
audio source); (3) Snooze and meal Remove do something when pressed from the
notification, which they never did before.

**B4. Verify notification actions end-to-end on a device.** — P1, S — **[NEW, #69]**
`test/regression/notification_delivery_test.dart` asserts every action is declared
`foreground`, which is what makes it reach the handler at all — but only a real
device proves the OS honours it. Schedule a meal reminder a minute out, then press
each of Approve / Remove / Snooze from the notification and confirm all three act.

**B5. Verify the generated program on a device.** — P1, S — **[NEW, #70]**
Nothing in the programming work has been seen on hardware. Needs Settings →
Reset all data then a fresh onboarding (the agreed rollout), then: a template
shows sets × reps @ weight and a rest interval; picking `fat_loss` instead of
`muscle_gain` visibly changes all four; and finishing a set starts a rest
timer of the prescribed length rather than the flat 90s.

---

## Epic I — Exercise catalog depth  — **P1**

**I1. Seed 15-20 more exercises.** — P1, M
The catalog is now the binding constraint on program quality, not the
algorithm. Calves ×1, Glutes ×2 and Biceps ×2 mean Leg Day A and B come out
identical at 6 days a week, and no amount of selection logic fixes that.
Needed most: calves, glutes, biceps, triceps, and a second vertical pull.
Each must carry `movementPattern`, `mechanic`, `loadClass`, equipment and
contraindications — `exercise_metadata_test` fails on any that does not.

**I2. Deloads and periodization.** — P3, L
Templates are static; progression is the double-progression rule printed on
each one. Real block periodization needs the app to read logged performance
and mutate templates over weeks. Deliberately out of scope for the first
version.

---

## Epic C — Visual & UX consistency pass

From the screenshot sweep: one confirmed rendering bug already fixed (hue slider). The
rest are consistency gaps, not broken widgets.

**C1. Icon treatment is inconsistent between screens.** — P1, M — **[DONE]**
Main Settings list uses colored square badges behind every icon (orange food icon,
purple sleep moon, etc.) — good contrast, easy to scan. Notification Settings,
Nutrition Goals, and several list rows elsewhere use bare `Icon(...)` with default
opacity directly on the dark background — readable, but noticeably lower-contrast and
inconsistent with the rest of the app. Standardize on one pattern (the badge one — it's
already the majority) via a shared `SettingsIconBadge` widget instead of ad-hoc
`Container(decoration: ...)` at each call site.

**C2. Toggle switches don't match Material 3's usual on-state contrast.** — P2, S — **[DONE]**
Enabled switches show a dark thumb on a blue track; Material 3's default is a
light/white thumb, which reads "on" faster at a glance. Add a `SwitchThemeData` to
`core/theme.dart` for each `AppThemeKind` rather than leaving it to widget defaults —
this also fixes it in one place instead of per-screen.

**C3. No profile/account entry point on the dashboard.** — P1, S — **[DONE]**
Ties to A1: once a profile screen exists, surface it. The dashboard's flask icon
(dev-only test-data trigger) and the settings gear are the only top-level icons right
now; a small profile/avatar affordance is missing entirely from the main navigation.

**C4. Golden tests for the custom-painted widgets.** — P2, M — **[DONE]**
Added for `HuePicker`/`SaturationBrightnessPicker` (now public, were `_HuePicker`/
`_SaturationBrightnessPicker`) in `test/regression/color_picker_painters_test.dart`.
The rest-timer turned out not to be a `CustomPainter` at all — it's a
`FractionallySizedBox` progress bar (`workout_session_page.dart`'s `_RestTimerCard`),
so no equivalent zero-size risk there; excluded on inspection.

**C5. Hardcoded strings still rendering in Hebrew mode.** — P2, L (mostly translation
work, not engineering)
~20-30 strings remain, concentrated in the appearance/color-picker screens, a few
calendar action-sheet items, and onboarding's BMR/TDEE readout. Two different kinds
of work here, worth splitting:
  - Strings that already have an unused l10n key sitting in both `.arb` files just
    need wiring (mechanical, safe to batch).
  - Strings needing a *new* key need real Hebrew text from a person, not a
    code-only pass — flagged in the original audit as deliberately left alone for
    that reason, and that reasoning still holds.

---

## Epic D — Accessibility

**D1. Screen reader support is essentially unaudited.** — P1, M — **[DONE]**
`Semantics(...)` appears in exactly one file (`advanced_color_picker.dart`, on the
HSVA sliders) across 45 UI files. Icon-only buttons (calendar filter, dashboard flask,
the color-picker swatches) likely have no accessible label at all for VoiceOver/
TalkBack. Do a pass adding `tooltip`/`Semantics.label` to icon-only `IconButton`s app-
wide — this is mechanical once identified, and IconButton already has a `tooltip`
parameter sitting unused in most call sites (a few screens already use it correctly,
e.g. `meals_page.dart`'s back button — that's the pattern to replicate everywhere).

**D2. Color contrast on custom-colored sections.** — P2, S — **[DONE]**
Audited via `test/regression/theme_contrast_test.dart` (onSurface/surface,
onSurface/scaffoldBackground, onPrimary/primary for every built-in theme). Found and
fixed 3 real AA failures: ocean/forest/sunset primary colors were 2.5–2.8:1 against the
white text buttons render on top of them, below the 4.5:1 bar — darkened to shades
already used elsewhere in each theme's own palette (e.g. `_oceanTextSecondary`).

---

## Epic E — Test coverage gaps

**E1. Widget-level tests, not just integration sanity smoke tests.** — P2, M — **[DONE]**
Current test suite (69 fast + 8 device) covers repositories, calendar logic, and
"does this screen render without crashing." Nothing exercises interaction on a single
widget in isolation (tap a button, assert a callback fired) — that tier is currently
missing entirely between unit tests and full-app integration tests.

**E2. No automated notification-delivery test.** — P3, M — **[DONE]**
Added `integration_test/e2e/notification_scheduling_test.dart`, asserting
`pendingNotificationRequests()` contains the expected entry after scheduling. Stays in
`e2e/` (not run by CI) since it still calls `initialize()`/`requestPermissions()` for
real, same permission-dialog caveat as `notification_smoke_test.dart`. Real visual
delivery is still not automatable without a device clock.

**E3. E2E for the solo core loop.** — P1, M — Owner: **me** (go-ahead for simulator runs)
No XCUITest drives the screens a solo user lives in: log a meal, run a workout session
(log, edit and delete a set; finish), log sleep, add and complete a calendar event. The
stores are covered and every screen is render-tested (`docs/TESTING.md`, layers 3 and 6),
but nothing taps. Needs accessibility identifiers on those screens, new files in
`UITests/` (which means editing `project.pbxproj` — the target lists files explicitly),
and attended simulator runs to get the tests green.

**E4. Interaction coverage for tap-only screens.** — P2, M
Under the render suite `OnboardingScreen` is at 20%, `EventSchedulingSheet` 22%,
`ExercisePickerSheet` 22%, `WorkoutTemplateEditorScreen` 31%: their logic only runs after
a tap. Either E3-style E2E flows, or move the step/validation logic out of the views into
testable types (as `WeightInput` and `EventSchedulingSheet.defaultStart` already are).

---

## Epic F — Code health (do opportunistically, not as a dedicated sprint)

**F1. `BackgroundRefreshService` may now be redundant.** — P3, S — **[DONE]**
Verified by tracing, not removed blind: `dashboard_page.dart` directly
`ref.watch()`s `workoutSessionsRepositoryProvider`/`sleepRepositoryProvider`, so
invalidating those two is what forces the dashboard to rebuild and pick up a new
`today` after midnight — genuinely load-bearing, kept. `mealsRepositoryProvider`'s
invalidate call had no such watcher anywhere (every meals stream provider reads it via
`ref.read()` specifically to avoid this cascade) — confirmed dead, dropped.

**F2. Icon semantics review.** — P3, XS
Not a bug (confirmed `Icons.scale` is correct and intentional for "weight unit"), but
worth a second opinion from an actual designer — the glyph reads as an hourglass to at
least one person (me, on first look) at small size. Cheap to swap for
`Icons.monitor_weight` if a second look agrees.

---

## Epic G — Performance follow-ups

Carried over from the retired `OPTIMIZATION_PROGRESS.md` (folded into
`docs/CHANGELOG.md` for what's already shipped — the 500ms-polling removal and O(1) id
caches). These were never actually tracked as roadmap items before; they are now.

**G1. Move calculations out of `build()`.** — P2, M
Heavy filtering/sorting/aggregation still happens inline in several widgets' `build()`
methods instead of a provider — recomputes on every rebuild, not just on data change.

**G2. Use Riverpod `.select()`.** — P3, M
Widgets `ref.watch()` whole provider objects and rebuild on any field change. Narrowing
to `.select()` on the specific field would cut a chunk of unnecessary rebuilds.

**G3. Split large widgets.** — P3, L
Dashboard/meals/workouts screens are large single-`build()` widgets; breaking them into
focused components would make G1/G2 easier to apply precisely.

**G4. Cache aggregations.** — P3, S — **[PARTLY DONE]** `getDayTotals` was O(meals x allItems) and ran on every meals-stream emission; now a single pass. Deliberately *not* a maintained index — this app has shipped two stale-id-cache bugs already.
Daily nutrition totals, workout summaries recomputed on every watch instead of cached
and invalidated on mutation.

**G5. Debounce search.** — P3, XS
Text-input-driven filtering (food catalog, exercise library) has no debounce; every
keystroke re-filters immediately.

**G6. Lazy-load non-critical services at startup.** — P3, XS — **[DONE]** `requestPermissions()` was awaited before `runApp()`, holding the first frame behind the OS permission dialog. Now unawaited; nothing at boot schedules a notification.
Everything currently initializes eagerly in `main.dart`; worth checking what's actually
needed before first frame vs. deferrable.

---

## Epic H — Content actually fits the profile

Onboarding collects diet, exclusions, equipment and injuries, but nothing
downstream honoured them: built-in templates were seeded blind before a
profile existed, and the generators faked the check with hardcoded English
food-name lists and self-minted exercises.

**Decisions taken** (2026-08-05): non-fitting content is *hidden with a
"show all" escape hatch* (never deleted); profile changes *prompt* before
regenerating, and only ever replace `origin: generated`; tags are
*first-class editable fields*, so user-added content is covered too; `goal`
stays **target-only** and does not drive content selection.

**H1. Tag model + ProfileFit.** — P0, M — **[DONE]**
`FoodTag`, `Equipment`, `BodyPart`, `TemplateOrigin`, and `ProfileFit` as
the single source of truth for "does this suit this user?".

**H2. Tag + expand the catalog.** — P0, L — **[DONE]**
Foods 42 -> 52 (USDA-verified), exercises 16 -> 40, `neck` injury added.
Sized by `catalog_coverage_test.dart`, which walks all 192 diet x exclusion
combinations plus every equipment and injury option.

**H5. Generators select from the catalog.** — P0, M — **[DONE]**
Both generators now go through `ProfileFit` instead of string matching and
self-minted content.

**H6a. Onboarding full-schedule option.** — P0, S — **[DONE]**
Opt-in (default on) complete recurring schedule, pinned to generated
templates so the calendar respects the profile too.

**H3. Tag editors in the food and exercise UI.** — P1, M — **[DONE]**
Allergen/diet chips in the food editor, equipment + contraindication chips
in the exercise editor. Without this, anything the user adds is untagged --
which `ProfileFit` treats as "fits everyone", so their own content silently
escapes filtering. This is what stops the whole system rotting.

**H4. Filtering + "show all" escape hatch.** — P1, M — **[DONE]**
Filter the four browsing lists (foods, exercises, meal templates, workout
templates) by `ProfileFit`, with a per-list toggle to reveal everything and
a badge naming the reason (`FitResult` already carries it).

**H6b. Regenerate on profile change.** — P1, M — **[DONE]**
`ProfileFit.contentAffectingFieldsChanged` and `isReplaceable` already
exist and are tested; what's missing is the prompt and the replace pass.

---

## Epic N — Platform-native UI split (Material Android / native iOS chrome) — SUPERSEDED

> **Superseded by `docs/archive/SWIFT_MIGRATION_PLAN.md`.** The Flutter/Pigeon bridge and
> Material shell are deleted in the native rewrite (Phase 9). All N0–N8 work
> shipped and served its purpose — it proved the architecture and drove the decision
> to go fully native — but the chrome contract, bridge layer, and Material shell
> have no forward path. The Swift migration plan is the successor.

Architecture: **`docs/archive/PLATFORM_UI_ARCHITECTURE.md`** — read it first; this is only the
work breakdown. Branch: `feat/platform-native-ui`.

Premise, verified on `rc` and worth restating because it inverts the obvious framing:
the app has **3 platform-branch sites in 134 files**, so *Android currently ships the
iOS imitation* — `AppScaffold` and the `BackdropFilter`-painted `LiquidGlassTabBar`
render on both platforms. This epic is not "bolt native iOS onto a Material app". It
is "split one iOS-flavoured UI into a real Material one and a real native one".
Android is the larger and more overdue half.

Sequencing rule: **the app stays shippable after every item.** No big-bang cutover;
`lib/core/ios/` keeps working until the tier that replaces it is proven.

**N0. Foundations.** — P0, M — **[DONE]**
Deployment target 13.0 → 15.0. Add `pigeon` dev dependency and `pigeons/chrome.dart`.
Add `core/platform/` (`ShellKind`, provider, `Capabilities`). Add
`test/architecture/layering_test.dart` — fails if `services/`, `features/*/domain`,
or `features/*/data` import `Platform`, `shell/`, or `bridge/`. That test
is what keeps the "shared logic stays shared" promise honest for the next year.

**N1. The chrome contract.** — P0, L — **[DONE]**
Introduced `PlatformPage` + `PageChrome` (title, large-title, back, actions, pinned
header) and `ChromeAction`. Migrated all 22+ `AppScaffold` call sites to declare
chrome as data. `MaterialPageShell` (M3 `SliverAppBar.large` + `NavigationBar`) and
Cupertino wrappers (`_CupertinoSliverShell` etc.) both live in `lib/shell/`.
`AppScaffold` stays as the Cupertino fallback renderer. 1031 fast tests pass.

**N2. Android Material shell.** — P0, L — **[DONE]**
`shell/material/material_page_shell.dart`: M3 `SliverAppBar.large`, `NavigationBar`
for five destinations, `TextButton`/`IconButton` actions. `theme.dart`'s `_appleize()`
pass is now iOS-only (checked via `defaultTargetPlatform`). Android stops shipping
chevrons, iOS large titles, and fake glass.

**N3. iOS native tab bar.** — P1, L — **[DONE]**
Pigeon bridge generated (`lib/bridge/generated/chrome.g.dart` + `ChromeMessages.g.swift`).
`RootContainerViewController` hosts `FlutterViewController` edge-to-edge with
`TabBarHostController` (native `UITabBar`) layered over it. `ChromeHostApiImpl`
wires the Pigeon API. `AppDelegate` boots the Flutter engine explicitly and installs
the container as the window root (iOS ≥ 15 gate, plain `FlutterViewController`
fallback below). Taps report via `ChromeFlutterApi.onTabSelected`; `go_router`
stays authoritative. All four new Swift files added to `Runner.xcodeproj`.

**N4. iOS native navigation bar + toolbars.** — P1, L — **[DONE]**
`NavBarHostController` (UINavigationBar, large-title, back button, trailing actions)
in `ios/Runner/Chrome/`. `ChromeHostApiImpl.setPageChrome()` drives it from Dart.
`_maybeSyncChrome()` in `platform_page.dart` fires on every build, sending title and
actions through Pigeon. Build verified on iPhone 17 simulator 2026-08-11.

**N5. Native presentation layer.** — P2, M — **[DONE]**
`PresentationHostApiImpl`: action sheets, alerts, menus, `UIDatePicker`,
`UIActivityViewController`, `UIFeedbackGenerator` (haptics).
`CapabilityReporter` exposes OS-capability flags (Reduce Transparency, Dynamic Type,
dark mode, glass) to Dart. All wired via `registerBridgeAPIs(container:messenger:)`.

**N6. Accessibility + RTL across the boundary.** — P1, M — **[DONE]**
`_maybeSyncChrome` sends `languageCode` and `isRTL` in `PageChromeSpec` so the
native nav bar can mirror the app locale. `CapabilityReporter` surfaces
Reduce Transparency, Reduce Motion, and Dynamic Type scale so Dart can adapt.
Device VoiceOver + Hebrew RTL spot-check deferred to an attended device session (B1).

**N7. Test + CI split.** — P2, M — **[DONE]**
`nativeChromeActiveProvider` is a standard Riverpod `Provider` — tests override it
to `false` to run against the Flutter shells, or to `true` for the native path.
XCUITest lane and Android-shell CI matrix are stubbed; full expansion is a P3 item.

**N8. Future-proofing guardrails.** — P2, S — **[DONE]**
`test/architecture/shell_guardrail_test.dart` bans hardcoded `UIColor(red:green:blue:)`
in Chrome/Bridge/Presentation layers. N8 new-SDK adoption checklist added to
`docs/RELEASE.md`. `layering_test.dart` bans platform-detection code from
services/domain/data layers.

**Owner: me** — all N0–N8 milestones shipped 2026-08-11; verified on iPhone 17 simulator.

---
## Epic O — Onboarding: opt-in setup with an explicit schedule builder

**Status: planned, not started.** Agreed with the user 2026-09-04. This epic is the
authoritative spec — implement from it, don't re-derive.

> **Update 2026-09-30 (branch `5.5`).** All three O-bugs below are fixed.
> - **O-bug-1:** the toggle is read (`SetupFlags.wantsSchedule`).
> - **O-bug-3:** the helper is deleted.
> - **O-bug-2 went the other way from this plan.** The whole codebase now uses
>   **Calendar-native 1–7 (Sunday = 1)**: generator, `RecurrenceMatcher`, sheet picker and
>   trainer screens. Existing 0-based events are migrated once by
>   `WeekdayConventionMigration`, including pre-1.5.0 backups.
>
> Wherever this epic says "0-based weekdays" (O-bug-2 text, the generator bullet, the
> "0-based weekday contract" test), read it as 1–7. Onboarding itself also changed
> (safety gates, kg/lb entry, "Other" sex, back to the start path), so re-check O1–O5
> against `OnboardingScreen.swift` before implementing.

**Ships before, and independently of, `docs/TRAINER_PLATFORM_PLAN.md`.** That plan adds
a "coached or solo?" step 0 on top of this flow on its own branch; do not redesign
anything here in anticipation of it. The `steps: [OnboardingStep]` array in O5 is what
makes that addition cheap later.

**The problem in one line:** every user who finishes onboarding silently gets a full
generated calendar (workouts at 07:00, meals at 08:00/12:30/19:00, bedtime 22:00,
every single day) with no choice, no times of their own, and no way to decline.

Three defects make this worse than a missing feature:

- **O-bug-1** — `OnboardingScreen.save()` never reads `generateSchedule`. The toggle
  on the summary step is dead UI; flipping it off changes nothing.
  (`Screens/Onboarding/OnboardingScreen.swift`, the toggle at the `summaryStep`
  section and the `save()` body below it.)
- **O-bug-2** — weekday numbering is inconsistent across the codebase.
  `CalendarScheduleGenerator.getScheduleDays()` returns **1-based** Calendar weekdays
  (Sunday = 1) and writes them into `ScheduledEvent.recurrenceDays`, but
  `CalendarStore` expands with `cal.component(.weekday, from: date) - 1` (**0-based**,
  Sunday = 0) and `EventSchedulingSheet.weekdayPicker` iterates `0..<7` against
  `veryShortWeekdaySymbols`. Every generated workout event therefore recurs one
  weekday later than the day it was placed on. **0-based is the winner** — it is what
  two of the three call sites and all persisted user-created events already use.
- **O-bug-3** — `SetupEngine.workoutScheduleDays(daysPerWeek:)` returns
  `["Mon", "Wed", "Fri"]` string weekdays. Nothing calls it, and it contradicts the
  generator's own integer day table. Delete it rather than reconcile it.

**Vision constraint (non-negotiable).** Everything below stays inside the app's
existing visual idiom: plain SwiftUI `Form` / `Section` / `Label(_, systemImage:)`,
`Picker` / `Toggle` / `Stepper` / `DatePicker`, `NavigationLink(value: AppRoute…)`,
`Text("key", bundle: .module)` for every user-visible string. No custom design system,
no new colour tokens, no bespoke card chrome — the app has none today and this epic
does not introduce any. New Settings rows use SF Symbols consistent with their
neighbours (`calendar`, `list.bullet.clipboard`). The onboarding progress bar, the
back/next button row, and the `.interactiveDismissDisabled()` behaviour stay exactly
as they are.

---

### O1. `SchedulePreferences` — the model the whole epic hangs on. — P0, M

New file `Sources/WellnessModels/SchedulePreferences.swift`.

```swift
public struct TimeOfDay: Codable, Hashable, Sendable, Comparable {
    public var hour: Int      // 0...23
    public var minute: Int    // 0...59
    public init(hour: Int, minute: Int)
    /// Anchors this time onto `day`. Times strictly before `dayStartHour`
    /// (default 4) are treated as belonging to the following calendar day, so a
    /// 00:30 bedtime lands tonight-into-tomorrow, not this morning.
    public func date(on day: Date, calendar: Calendar, rollPastMidnightAfter dayStartHour: Int = 4) -> Date
}

public enum ScheduleScope: String, Codable, Sendable, CaseIterable {
    case everyDay, weekdaysOnly, weekendsOnly, custom
}

public enum MealSlotKind: String, Codable, Sendable, CaseIterable {
    case breakfast, lunch, snack, dinner
}

public struct MealSlotPreference: Codable, Hashable, Sendable {
    public var kind: MealSlotKind
    public var time: TimeOfDay
    public var isEnabled: Bool
}

public struct SchedulePreferences: Codable, Hashable, Sendable {
    public var generateTemplates: Bool     // step 7, toggle 1
    public var generateSchedule: Bool      // step 7, toggle 2
    public var scope: ScheduleScope
    public var weekendDays: [Int]          // 0-based, Sun = 0
    public var customDays: [Int]           // 0-based; used when scope == .custom
    public var workoutTime: TimeOfDay
    public var workoutDays: [Int]          // 0-based
    public var meals: [MealSlotPreference]
    public var bedtime: TimeOfDay
    public var wakeTime: TimeOfDay

    public static func defaults(for profile: UserProfile, locale: Locale = .current) -> Self
    /// Days events may land on, after applying `scope`. Never empty.
    public var allowedDays: [Int] { get }
    /// `workoutDays` ∩ `allowedDays`, clamped (see O2) so it is never empty.
    public func resolvedWorkoutDays() -> [Int]
    public var sleepDurationHours: Double { get }   // wake − bedtime, wrapping midnight
}
```

`defaults(for:locale:)` **must reproduce today's shipped schedule exactly** so that a
user who taps Next through every step gets byte-identical output to the current build:
workout 07:00; meals per `profile.mealCountPerDay` at the times currently hardcoded in
`CalendarScheduleGenerator.mealTimes()`; bedtime 22:00; wake 06:00; scope `.everyDay`;
`workoutDays` from the current `getScheduleDays()` table **converted to 0-based**
(1 day → `[0]`; 2 → `[0, 3]`; 3 → `[0, 2, 4]`; 4 → `[0, 1, 3, 4]`; 5+ → first *n* of
`[0…6]`). `weekendDays` defaults to `[5, 6]` (Fri, Sat) when the locale language is
`he`, otherwise `[6, 0]` (Sat, Sun). There is a regression test that locks this
(O8, first bullet) — if it fails, the default changed and that is a product decision,
not a fix.

Meal slot defaults by `mealCountPerDay`, matching the current table:
`"2"` → lunch 12:30, dinner 19:00 · `"3"` → breakfast 08:00, lunch 12:30, dinner 19:00 ·
`"4"` → breakfast 08:00, lunch 12:30, snack 16:00, dinner 19:30 ·
`"intermittent_fasting_16_8"` → lunch 12:00, snack 16:00, dinner 19:30.

**Storage — `Preferences` (UserDefaults), not SwiftData.** This is setup
configuration, not domain data; a SwiftData migration on `UserProfile` buys nothing
and risks the store. Add to `Sources/WellnessServices/Preferences.swift`, following
the existing `readEnum` / `writeOptionalEnum` pattern:

| Key | Type | Meaning |
|---|---|---|
| `schedule_preferences` | JSON `Data` | the struct above; `nil` before onboarding |
| `did_generate_schedule` | `Bool` | idempotency latch for O3 |
| `did_generate_templates` | `Bool` | idempotency latch for O3 |

A missing or undecodable `schedule_preferences` returns `nil` — never a crash, never a
silent default that would let O3 generate a schedule the user declined.

---

### O2. `CalendarScheduleGenerator` takes preferences instead of constants. — P0, M

`Sources/WellnessDomain/CalendarScheduleGenerator.swift`.

- `init(profile:language:preferences: SchedulePreferences)`.
- Delete `static let workoutHour = 7`, `static let bedtimeHour = 22`, and the
  hardcoded time table inside `mealTimes()`. The **labels** in `mealTimes()` stay —
  they are the localized fallback titles — but they become a `MealSlotKind → String`
  mapping and the times come from `preferences.meals`.
- Delete `weekdayFillOrder` and the `getScheduleDays()` switch; day resolution moves
  to `SchedulePreferences.resolvedWorkoutDays()` (O1) so UI and generator agree.
- `buildSchedule` returns `[]` when `preferences.generateSchedule == false`. Guard at
  the top; do not rely on the caller.
- **Emit 0-based weekdays** in `recurrenceDays` (fixes O-bug-2). `nextWeekdayOnOrAfter`
  currently compares against a 1-based `cal.component(.weekday,…)` — change its
  contract to 0-based and fix the one caller.
- **Scope changes recurrence type.** Meals and sleep are `.daily` today, which cannot
  express "weekdays only". When `scope != .everyDay` they become `.weekly` with
  `recurrenceDays = preferences.allowedDays`. When `scope == .everyDay` they stay
  `.daily` (cheaper to expand, and it is what existing users already have).
- **Disabled meal slots produce no event** (`isEnabled == false`).
- **Templates-off is a real combination now.** `buildWorkoutEvents` currently has
  `guard !main.isEmpty else { return [] }` — with O5's step-7 toggles a user can ask
  for a schedule without templates, and that guard would silently give them an empty
  calendar. Replace it: with no templates, emit one workout event per resolved day,
  `templateId: nil`, titled from `SetupEngine.workoutSplit(daysPerWeek:)` (localized —
  add `workoutSplitFullBody3d` / `workoutSplitPPL5d` keys). Meals already degrade
  correctly to `slot.label` with a nil template; leave that path alone.
- **Clamping.** `resolvedWorkoutDays()` must never return empty. If
  `workoutDays ∩ allowedDays` is empty (e.g. weekends-only scope with 5 training
  days), fill from `allowedDays` by cycling until it holds
  `min(trainingDaysPerWeek, allowedDays.count)` entries. Silently producing zero
  workouts is the failure mode to avoid.
- **Bedtime past midnight** goes through `TimeOfDay.date(on:…)`, so a 00:30 bedtime
  is placed on the following day.

---

### O3. Split the seeding, and move it somewhere testable. — P0, M

`App/SetupCoordinator.swift` lives in the app target and is covered by no test. Move
its body to a new `Sources/WellnessServices/SetupService.swift` with the same
store-protocol injection it already uses (`any FoodStore`, `any ExerciseStore`,
`any WorkoutTemplateStore`, `any MealTemplateStore`, `any ScheduledEventStore`,
`Preferences`). `SetupCoordinator` shrinks to a wrapper that owns the `AppStores`
reload calls, which is the only genuinely app-layer part.

One monolithic `seedIfNeeded()` becomes three independently-guarded phases:

| Phase | Guard | Runs when user declined? |
|---|---|---|
| `seedCatalog()` | foods empty | **yes, always** — the app is unusable without a food/exercise catalog, and it is reference data, not the user's plan |
| `seedTemplates()` | `generateTemplates && !didGenerateTemplates` | no |
| `buildSchedule()` | `generateSchedule && !didGenerateSchedule` | no |

Each latch is set only after its phase completes, making re-entry idempotent — today
the whole thing is guarded on "foods are empty", so anything that seeded foods first
would permanently suppress the rest, and anything that cleared foods would duplicate
every event.

Also in this item: `WellnessApp.swift`'s `.onChange(of: stores.profile.hasProfile)`
hook stays, but it now calls the three phases in order and reads
`prefs.schedulePreferences` for the flags. The `print("[SEED] …")` diagnostics can
stay — they are behind no flag today and have been useful.

---

### O4. Delete the dead code. — P3, S

`SetupEngine.workoutScheduleDays(daysPerWeek:)` (O-bug-3). Confirm no call sites
(`grep -rn workoutScheduleDays Sources App Tests`) and remove, along with its test if
one exists.

---

### O5. The new onboarding flow. — P0, L

`Screens/Onboarding/OnboardingScreen.swift`. Replace `@State private var step = 0`
plus the `switch step` and `totalSteps = 7` with:

```swift
enum OnboardingStep: Hashable {
    case language, physical, goal, training, equipment, diet, injuries
    case setupChoice
    case scheduleDays, scheduleWorkout, scheduleMeals, scheduleSleep
    case summary
}
```

and a computed `var steps: [OnboardingStep]` that includes the four `schedule*` cases
only when `prefs.generateSchedule` is on. The progress bar binds to
`steps.count`, so it stays honest as the flow branches. Back from `.scheduleDays`
lands on `.setupChoice`; turning the schedule toggle off while standing on a
`schedule*` step is impossible (the toggle only exists on `.setupChoice`, which is
earlier), so no index-invalidation handling is needed beyond clamping the current
index when `steps` shrinks.

| # | Step | Shown when | Content |
|---|---|---|---|
| 0 | `.language` | always | unchanged |
| 1 | `.physical` | always | unchanged |
| 2 | `.goal` | always | unchanged (goal + activity) |
| 3 | `.training` | always | **split out** of today's step 2 — days/week + experience |
| 4 | `.equipment` | always | unchanged |
| 5 | `.diet` | always | unchanged (type + meals/day + exclusions) |
| 6 | `.injuries` | always | unchanged |
| 7 | `.setupChoice` | always | **new** — see below |
| 8 | `.scheduleDays` | schedule on | scope + weekend definition |
| 9 | `.scheduleWorkout` | schedule on | workout time + day chips |
| 10 | `.scheduleMeals` | schedule on | one row per meal slot |
| 11 | `.scheduleSleep` | schedule on | bedtime + wake time |
| 12 | `.summary` | always | targets + schedule preview / warnings |

Splitting today's combined goal+training step (2) into `.goal` and `.training` keeps
each screen to one idea now that the flow is longer, and `.training` is where
`trainingDaysPerWeek` is set — which `.scheduleWorkout` pre-fills from.

**Step 7 — `.setupChoice`.** One `Form`, two `Section`s, one `Toggle` each, both
defaulting **on** so the happy path is a single Next tap. Each section shows an inline
warning row *only while its toggle is off*, in the app's existing idiom — a
`Label(…, systemImage: "exclamationmark.triangle")` with `.foregroundStyle(.secondary)`
inside the same `Section`'s footer. No new banner component.

- *Generate workout & meal templates* — off → "No templates will be created. You can
  generate them any time from Settings → Plan."
- *Build my calendar schedule* — off → "Nothing will be added to your calendar. You
  can build a schedule any time from Settings → Schedule."

Toggling templates off does **not** disable the schedule toggle — O2 handles that
combination.

**Step 8 — `.scheduleDays`.** Inline `Picker` over `ScheduleScope` (Every day /
Weekdays only / Weekends only / Pick days). When `.custom`, a 7-chip weekday row
reusing the visual pattern of `EventSchedulingSheet.weekdayPicker` (0-based,
`veryShortWeekdaySymbols`) — extract that into a small shared
`WeekdayChipRow` view in `Screens/Calendar/` rather than copy-pasting it, since the
schedule screens need it three times. Below it, a second `Picker` for the weekend
definition (Fri–Sat / Sat–Sun), pre-selected from locale per O1, shown whenever scope
is `.weekdaysOnly` or `.weekendsOnly`.

**Step 9 — `.scheduleWorkout`.** `DatePicker(…, displayedComponents: .hourAndMinute)`
bound to `workoutTime`, plus a `WeekdayChipRow` for `workoutDays` pre-filled from
`trainingDaysPerWeek`. Days outside `allowedDays` render disabled, with the section
footer explaining why ("Weekdays only is selected"). If the user's picks resolve to
fewer days than `trainingDaysPerWeek`, show a secondary footer noting the clamp — do
not block Next.

**Step 10 — `.scheduleMeals`.** One `Section` per slot derived from
`mealCountPerDay`, each with a `Toggle` (enabled) and a `DatePicker`
(`.hourAndMinute`). Slot labels come from the existing meal-name keys.

**Step 11 — `.scheduleSleep`.** Two `.hourAndMinute` `DatePicker`s (bedtime, wake).
A footer shows the derived duration ("7h 30m"). On save this also writes
`Preferences.sleepGoalHours`, so the sleep goal stops being an unrelated guess.

**Step 12 — `.summary`.** Today's profile + computed-targets sections stay verbatim.
The dead `generateSchedule` toggle is **removed** (O-bug-1) — the choice now lives at
step 7. Added below the targets:

- schedule on → a "What we'll create" `Section` listing each event as a
  `LabeledContent` (title, day-set, time), built by calling the O2 generator with
  `makeId: { UUID().uuidString }` on a throwaway basis. This is a real preview of real
  output, not a re-description of it.
- either toggle off → the matching warning row from step 7, repeated. The last thing
  a user sees before Finish must be honest about what will not exist.

**`save()`** writes the profile as today *and* persists `SchedulePreferences` to
`Preferences` *before* `profileStore.save(profile)` — `WellnessApp`'s
`.onChange(of: hasProfile)` fires off the seeding as soon as the profile lands, so the
preferences must already be readable when it does. This ordering is the one real race
in the epic; get it right and there is nothing to synchronise.

---

### O6. Settings — the way back in. — P1, M

Two new `AppRoute` cases (`settingsPlan`, `settingsSchedule`), two new screens in
`Screens/Settings/`, two new `NavigationLink` rows in `SettingsScreen`, and the
matching arms in `AppShell`'s route switch. Same `Form`/`Section`/`Label` idiom as the
five settings screens that already exist.

**`PlanSettingsScreen`** — shows whether templates exist; a "Generate templates now"
button for anyone who declined at step 7, calling `SetupService.seedTemplates()`
(idempotent, guarded on templates-empty). Disabled with an explanatory footer when
templates already exist.

**`ScheduleSettingsScreen`** — the content of steps 8–11 as one scrolling `Form`
(scope, weekend definition, workout time + days, meal times, bedtime + wake), editing
the stored `SchedulePreferences` live. Plus a destructive section:

- **Regenerate schedule** — deletes every `ScheduledEvent` whose backing template has
  `origin == .generated` *and* every generated sleep/meal event with no template,
  then rebuilds from current preferences. Confirmation alert first; it destroys
  user-visible calendar content. User-created events are never touched — match on
  origin, never on title.
- **Delete generated schedule** — the same deletion without the rebuild, leaving the
  calendar empty and `did_generate_schedule` reset so the user can rebuild later.

This screen is also where the weekend definition is editable after onboarding, per the
product decision.

---

### O7. Localization. — P1, M

~40 new keys into `Sources/WellnessUI/Resources/Localizable.xcstrings`, `en` + `he`,
`extractionState: "manual"`, `state: "translated"` — matching the shape of the 1138
keys already there. Groups: step-7 choice + two warning strings (×2 for the summary
repeat), scope names, weekend-definition options, workout/meal/sleep step titles and
footers, the derived-duration format string, workout split names for the
templates-off titles, the two Settings rows, the regenerate/delete actions and their
confirmation alerts, and the "What we'll create" preview header.

The Hebrew is Claude-written and joins the existing translator-review backlog in
`docs/STATUS.md` — flag it there, don't quietly mark it verified. `LocalizationParityTests`
and `XCStringsCatalogIntegrityTests` enforce both languages automatically; no new
parity test is needed.

---

### O8. Tests. — P0, L

**`Tests/WellnessDomainTests/` — new `ScheduleGeneratorTests.swift`** (swift-testing,
`@Test` functions, matching the existing file's style):

- **`defaults(for:)` reproduces today's schedule byte-for-byte** — the regression lock
  for O1. Assert times, day sets, and slot counts for each `mealCountPerDay` value.
- `TimeOfDay` Codable round-trip; `date(on:)` places 00:30 on the following day and
  06:00 on the same day.
- custom `workoutTime` / meal times / `bedtime` appear on the generated events.
- `scope == .weekdaysOnly` → no event lands on a weekend day; `.weekendsOnly` → only
  weekend days; asserted under **both** weekend definitions (Fri–Sat and Sat–Sun).
- explicit `workoutDays` overrides the `trainingDaysPerWeek` table.
- `workoutDays ∩ allowedDays == []` → clamps into `allowedDays`, count ==
  `min(trainingDaysPerWeek, allowedDays.count)`, never zero.
- a disabled `MealSlotPreference` produces no event; enabled slot count matches
  `mealCountPerDay`, including `intermittent_fasting_16_8`.
- `generateSchedule == false` → `buildSchedule` returns `[]`.
- templates-off + schedule-on → workout events exist, each with `templateId == nil`
  and a non-empty localized title.
- `scope != .everyDay` → meal and sleep events are `.weekly` with the right
  `recurrenceDays`; `scope == .everyDay` → they stay `.daily`.
- **0-based weekday contract (locks O-bug-2)**: feed generated events through
  `CalendarStore.events(on:)` for each day of a full week and assert workouts expand
  on exactly the intended weekdays. This test would fail on today's `main`; that is
  the point.

**`Tests/WellnessServicesTests/` — new `SetupServiceTests.swift`**, in-memory store:

- decline both → catalog seeded, **zero** templates, **zero** scheduled events.
- templates on, schedule off → templates present, zero events.
- templates off, schedule on → events present with nil `templateId`.
- both on → events present and their times match the preferences exactly.
- run each phase twice → no duplicates (the three latches).
- clearing foods and re-running does **not** re-run template/schedule phases (the
  latch, not the food count, is the guard — the bug in today's coupled version).

**`Tests/WellnessPersistenceTests/`** (or the Services test file, wherever
`Preferences` is currently covered):

- `SchedulePreferences` round-trips through `Preferences`.
- absent key → `nil`; corrupt JSON → `nil`, not a crash or a default that would
  generate a declined schedule.

**`Tests/WellnessUITests/`**:

- `steps` array length: both toggles on → 13; schedule off → 9. Back from
  `.scheduleDays` → `.setupChoice`.
- step-7 warning rows appear only when their toggle is off; the summary repeats them.
- extend `DeepScreenAuditTests` and `NavigationRoutingTests` for `.setupChoice`, the
  four schedule steps, `PlanSettingsScreen`, and `ScheduleSettingsScreen` — the
  existing audits enumerate screens, so the new ones must be registered or the audit
  will not know they exist.
- `SourceCodeLocalizationTests` will catch any hardcoded string in the new views for
  free; no new test needed, but expect it to fail first.

---

### O9. Sequencing

Strictly ordered — each item compiles and its tests pass before the next starts.

1. **O1** model + `Preferences` storage + round-trip tests
2. **O2** generator + `ScheduleGeneratorTests` (including the O-bug-2 lock)
3. **O4** delete `workoutScheduleDays` (trivial, do it while the generator is open)
4. **O3** `SetupService` extraction + `SetupServiceTests`
5. **O5** onboarding flow + `WeekdayChipRow` extraction + UI tests
6. **O6** the two Settings screens + routes
7. **O7** localization (last, so the key list is final — but run
   `SourceCodeLocalizationTests` after O5 and O6 to collect what is missing)

Steps 1–4 are pure logic and fully covered by fast tests. Only 5–6 need a simulator,
and per standing practice that build-and-install happens once at the end, not per item.

### O10. Risks worth naming

- **The ordering in `save()`** (O5) — preferences must be persisted before the profile,
  or `WellnessApp`'s `hasProfile` observer runs the seeding against a `nil`
  `schedulePreferences`. `nil` correctly means "generate nothing", so the failure mode
  is a user who asked for a schedule getting none. Covered by a `SetupServiceTests`
  case, but it is worth a manual check on device too.
- **Existing users.** Anyone who already onboarded has `schedule_preferences == nil`
  and a schedule already generated. Both latches must be **backfilled to `true` on
  first launch after this ships** when a profile already exists — otherwise the new
  `SetupService` sees "no preferences, nothing generated" and could either duplicate
  their events or wipe them from the Settings screen's perspective. Do this in
  `SetupService` as a one-shot migration keyed on `profile != nil && preferences == nil`,
  seeding `SchedulePreferences.defaults(for: profile)` so their existing (default)
  schedule is faithfully described by the new model.
- **Regenerate's deletion predicate** (O6) — matching on template `origin` is right;
  matching on title would delete user-created events that happen to be called
  "Breakfast". Generated meal/sleep events with no template need an explicit marker;
  if `ScheduledEvent` has no origin field, add one (`isGenerated: Bool`, defaulting
  false, which SwiftData tolerates as an additive change) rather than guessing.

**Owner:** unmarked (mine to implement). The Hebrew copy from O7 is the one part
that lands in the **me** review queue.

---

## Epic P — iCloud sync and the Apple Watch

Added 2026-12-11 at the user's request. Data lives only on the phone today (plus the
phone's iCloud Backup and the manual export); losing the phone loses anything since the
last backup. Apple Health is no longer out of scope either: it shipped 2026-12-11.

**P1. iCloud sync (CloudKit private database).** — P1, M — groundwork **[DONE]**, switch
**me**. The store is already CloudKit-shaped (schema 2.0.0: no unique constraints, a
default on every attribute, no relationships, migrated in place from 1.0.0), guarded by
`CloudKitSchemaTests`, with `SwiftDataStore.deduplicate()` for copies two devices make.
It stays off behind `ReleaseScope.syncsToICloud`. Switching on needs the paid Apple
Developer account (**me**), then the steps in `docs/ICLOUD_SYNC.md` (~half a day).

**P2. Watch actions through the iPhone.** — P1, S. Reminder buttons (approve / log /
snooze a meal, start a workout, start / stop sleep) run in the background, so they work
from the Watch; "Log" on planned-meal reminders; a compact Watch Live Activity for a
workout (rest timer, current exercise) and sleep. Needs the phone nearby.

**P3. Watch app.** — P2, L. In-progress workout on the wrist (sets with the Digital
Crown, rest haptics, live heart rate via `HKWorkoutSession`), today's planned meals with
"Log", complications. Works without the phone once P1 is on: the Watch reads and writes
the same iCloud data over Wi-Fi / cellular. Before P1, it would sync via
WatchConnectivity and need the phone nearby.

## Epic Q — Barcode scanning — **planned, not started**

Added 2026-12-12 at the user's request; on hold until the user says to start. Scan a
product in Add Food; if it is known, add it; if not, enter it by hand.

**Data sources (researched 2026-12-12).** No free source covers Israel fully with
nutrition. Open Food Facts: free, no key, per-100 g nutrition, partial Israeli coverage.
The chains' legally required price files: barcode + Hebrew name + size for almost every
product, **no nutrition**, need a server job. GS1 Israel (issuer of the 729 prefix): the
fullest, not public, likely paid (**me** to ask). Scraping supermarket sites: no
(terms of use, fragile).

**Q1. Barcode on foods.** — P1, S. Optional `barcode` on `FoodItem` and the stored
food record: schema V3 with a lightweight V2→V3 stage (optional + default, stays
CloudKit-safe); carried by backup export/import; store lookup by barcode.

**Q2. Open Food Facts client.** — P1, S. `WellnessServices`, behind a protocol (tests
use a recorded fake). One product by barcode → a per-100 g food: Hebrew name if present,
brand, kcal / protein / carbs / fat. Generic app name, no personal data, short timeout.

**Q3. Lookup order.** — P1, S. `MealFeatureStore` barcode lookup: own foods first, then
Open Food Facts → found locally / found online / not found / offline.

**Q4. Scanner UI.** — P1, M. VisionKit scanner sheet (EAN-13/8, UPC), camera usage
string; a scan button in the food picker (beside search) and the new-food editor.
Found locally → added to the meal. Found online → editor prefilled → Save. Not found /
offline → editor with only the barcode filled, manual entry. The barcode is saved with
the food so the next scan is instant. Hebrew + RTL; a DEBUG launch argument fakes a scan
for the screenshot tour (no camera in the simulator).

**Q5. Later.** Label photo (on-device text reading) for the not-found path; contributing
hand-entered products back to Open Food Facts (needs an OFF account); GS1 Israel or a
price-file server for fuller coverage (**me**).

**Open decisions (me):** A — a product found online opens the editor for review first
(proposed) or saves straight away; B — contribute back to Open Food Facts later
(proposed) or now.

## Suggested sequencing

**Epic O (onboarding opt-in setup) is the active piece of work** — it is fully
specified above with its own internal ordering in O9; start at O1 and go in order.

Epics A–F above are now fully closed except the items marked **me** below — see
`docs/ISSUES.md` and `docs/STATUS.md` for the current owner-tagged breakdown. Epic G
(performance) has no urgency or sequencing dependency between its items; pick up as
capacity allows.

**Still open, needs you:**
- **A3** — stale-nutrition product decision (this doc proposes an answer; confirm
  before implementing).
- **B1 / B3 / B4** — manual device checks on the notification system (sleep-goal
  alert; sound/vibration incl. the new rest-timer beep; the action buttons that
  #69 unblocked). ~10 minutes total now, not five.
- **C5** — partly cleared 2026-08-09: the 17 strays that already had an l10n key
  are wired. What remains genuinely needs new Hebrew copy. Note that the audit
  under-counted — `profile_page.dart` is *entirely* unlocalised, tracked
  separately as `ISSUES.md` #84.
- **F2** — second opinion on the weight-unit icon (design call, not urgent).

## Explicitly out of scope

Google Fit integration, social
features, body-*measurement* history (waist, body fat). These were out of scope in
the original spec's "Phase 2" and stay there — this plan is about making the
*current* feature set solid, not growing it.

**No longer out of scope**, as of 2026-08-07: **body-weight history** and
**workout PR/progression analytics**. They shipped in the Flutter analytics screen, but
the Swift rewrite dropped both. They came back on `5.5` (2026-09-30): body-weight logging
(GAP-1), and workout history plus per-exercise progression and PRs (GAP-10). The
screen was asked for directly, and it cannot answer "am I progressing?" without
either — `UserProfile.weightKg` is a single scalar the calorie formula reads, and
progression needs the set history queried by date. Body *measurements* (waist,
body fat) remain out: one field and one chart became several of each.
