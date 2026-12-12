# Debug Audit — 2026-09-28

Full-repo audit of branch `trainer-platform` @ `ccb95c9` (contains all of `main`).
**Findings only — nothing here has been fixed.** Promote items into `docs/ISSUES.md`
as they're picked up.

- `WK/` = `Packages/WellnessKit/Sources/`
- **Sev**: High = core flow broken or data loss for normal users · Med = wrong result / visible defect · Low = edge case, polish, latent
- **✔** = re-verified by reading the code after the audit (everything else was confirmed by one reviewer reading the code path; "Likely" = reasoned, not traced end to end)
- **Tracked** = relation to `docs/ISSUES.md`. "regr #N" = ISSUES marks #N fixed/port-forward, but the Swift code doesn't implement it.

## Verification run

| Check | Result |
|---|---|
| `swift test` (Packages/WellnessKit) | **290/290 pass** (docs say 265) |
| `xcodebuild` WellnessApp, iOS Simulator | **Build succeeded**, 7 unique warnings (below) |

Build warnings:
1. `Widgets/Info.plist` — extension `CFBundleShortVersionString` 1.0 ≠ app 2.0.0
2. `App/Resources/Assets.xcassets` — `AccentColor` referenced but not present
3. `WK/WellnessUI/Screens/Workouts/WorkoutSessionScreen.swift:733-734` — main-actor `session` / `elapsedSeconds` touched from a Sendable closure (Swift 6 data-race error in waiting)
4. `WK/WellnessTrainer/SampleClientData.swift:507, 532` — unreachable `default`
5. `WK/WellnessTrainer/SampleClientData.swift:544` — unused `persona`
6. `WK/WellnessUI/Screens/Calendar/CalendarScreen.swift:164` — unused `eventTypes`

---

## Resolution status (2026-09-30, branch `5.5`)

Everything in sections 1–16 is **fixed on `5.5`** with regression tests, except the rows
below.
- **Verification:** `swift test` 513/513 (was 290); app, widget and UITests build with
  zero warnings; 7 E2E tests.
- **Not yet done:** the E2E suite has not been re-run since the fixes, and no screen has
  been checked by hand. Both are in the table below.

| ID | Status | What's left |
|---|---|---|
| TST-3 | Fixed 2026-10-04 | Every file in `Tests/WellnessGoldenTests/Corpus` is replayed, and a test fails on an unreplayed file. `analytics.json` (outputs only) was deleted; `parity/` is gone (REPO-2). |
| TST-4 | Fixed 2026-10-04 | `allRoutesProduceView` still asserted `routes.count >= 20` and `allTabsHaveTitleKey` was always true. Replaced by the render suite and a catalog check. The whole test suite was rebuilt that day: `docs/TESTING.md`. |
| TR-6 | Partly | Partial edge buckets are flagged and dimmed, not rescaled. |
| TR-10 | Needs device check | Chart tap, scrub and hover were rebuilt on a custom gesture layer and never exercised on screen. |
| TR-14 / SEC-6 | **me** | Whether the trainer path ships in Release, and whether the QR domain `wellness.app` is owned. |
| SYNC-1 | Partly | Pruning resolved `pendingKeys` needs the real transport. |
| Plan §8 adherence split | Partly | Per-kind 7/28-day adherence exists in the domain; the UI still shows one blended number. |
| Plan D2/D19, §8 response metric | Deferred | Design work: a trainer's own solo profile; a goal-based response metric. |
| ARC-1 | Partly | Indexes added; child rows are still linked by string FK, not `@Relationship`. |
| ARC-4 | Partly | `LocalDate` drives the calendar and notifications; trainer code uses a private `DayKey`. Unify them. |
| ARC-6 | Partly | Vocabulary enums are used at the domain boundary; stored fields are still strings. |
| ARC-9 | Partly | The app runs on one store; the Body-weight sheet uses the shared store since 2026-12-11. Backup still creates its own `SwiftDataStore` (one-shot import/export). |
| SEC-3 | Deferred | An optional Face ID app lock. |
| PROD-6 | Done (2026-12-11) | HealthKit: reads and writes, see CHANGELOG. |
| GAP-11, GAP-12 | Deferred (decision) | Primary dashboard metric; imperial units (lbs folded into kg instead). |
| FR-1 remainder | Open | Weekly volume per muscle against `WorkoutProgramming` landmarks. |
| L6 | Fixed (2026-12-11) | `neglectedMuscle` adds untrained major muscles at 0 sets. |
| PERF-1 | Fixed (2026-12-12) | `meal(byId:)` on every store: one meal by predicate. A year of data (1,825 meals): 0.25 s → 0.0006 s. |
| PERF-2 | Fixed (2026-12-12) | The session screen loads only its exercises' history (`workoutSessions(containingExercises:)`, 0.13 s → 0.025 s for 250 sessions); Analytics reads all-time history once per visit, not per range switch. |
| PERF-3 | Fixed (2026-12-12) | The occurrence lookup is built once per change, not on every read; the foreground reschedule is skipped when events, completions, preferences, language and day are unchanged (`rescheduleNotificationsIfChanged`). All occurrence records are still loaded (small rows). |
| ARC-14 | Open (2026-12-12 audit) | `WellnessSync` (612 lines + tests) is used by nothing but its tests; the custom sync was for the server design that CloudKit replaced. Park it behind the trainer branch or drop it from the app's package. |
| ARC-15 | Open (2026-12-12 audit) | `WorkoutTemplateEditorScreen` and `EventSchedulingSheet` share ~138 identical lines (exercise rows, rest rows); a fix to one misses the other. `WorkoutSessionScreen` is 1,081 lines. Extract shared rows. |
| DOC-1 | Partly fixed (2026-12-12) — roadmap rewritten as phases, old one archived; `docs/ISSUES.md` part still open | `docs/ROADMAP.md` still has Flutter-era items (Epic G talks about Riverpod / `build()`; 34 such references) and calls Epic O "the active piece of work" though `SchedulePreferences` is not in the code. `docs/ISSUES.md` has 145 Flutter-era references. Rewrite Epic G for SwiftUI; close or re-scope Epic O. |
| CAL-20 | Fixed (2026-12-12) | The calendar reads the month's meals, sessions and nights (`CalendarHistorySource`, `loadHistory(around:)`): a log made from a plan item marks it done (`sourceEventId` or the occurrence's `linkedLogId`); the rest show as dots and under "Logged" in the day list (`unplannedLogs`). |
| CAL-21 | Fixed (2026-12-12) | A past occurrence not done is derived as `.missed` and shown dimmed with "Missed"; today and later stay planned. |
| CAL-22 | Fixed (2026-12-12) | A repeating event opened on a later day asks "from this day on" or "all days". From this day on splits the series (`updateEvent(_:fromDay:)`): the old one ends the day before, later per-day records move to the new one. |
| CAL-23 | Fixed (2026-12-12) | The demo plan starts at the history start; every seeded meal, session and night is made from a plan item, linked to it (`sourceEventId` + occurrence record); some are skipped so "missed" has examples. |
| A11Y-20 | Partly fixed (2026-12-12) | New `UITests/AccessibilityAuditTests` runs Apple's accessibility audit on every tour page and sheet. First run: 157 findings. Fixed: hint/secondary text drawn in `.tertiary` (low contrast) → `.secondary`; missed calendar events no longer at 50 % opacity; calendar arrows and set rows ≥ 44 pt; Edit buttons bigger; nutrition bars stack label over value at accessibility text sizes. Contrast check and system bar buttons left out of the gate (the contrast check flags plain black text). **67 left**: Form section headers/footers and chart labels that stop growing at the largest text sizes (system-drawn), one-line values clipped at accessibility sizes (dashboard/meal totals, profile goal, a few buttons), 3 small hit areas (text-field steppers in the meal editor, the template editor's Edit). Full list: run the test. |
| REPO-3 | **me** | Disk cleanup: `.dart_tool/` (31 GB), the untracked `ios/ android/ macos/ lib/ .fvm/` folders, and the Flutter parts of `build/`. Deleting them is irreversible, so it's left to you. From the repo root: `rm -rf .dart_tool ios android macos lib .fvm build/ios build/*.dill build/test_cache build/unit_test_assets build/native_assets`. The Xcode archive and IPA in `build/` stay. The old worktree's unique commit is saved as branch `archive/flutter-renderflex-fix`. |
| REPO-12 | **me** | `main`/`rc` are far behind; decide when `5.5` merges to `main`. |
| REPO-13 | **me** | `.claude/settings.local.json` allows keychain reads. |
| — | **me** | A manual pass on the simulator, a native Hebrew review of Claude-written strings, and ISSUES #9 (sleep device check) and #14 (denormalized nutrition). |

Also done beyond the original list:
- CI (`.github/workflows/swift.yml`);
- the privacy manifest;
- iPhone-only;
- version settings;
- a store-recovery screen;
- background refresh;
- App Shortcuts surfaced (the package provider was invisible to the system);
- a catalog tag migration for existing installs;
- a weekday-convention migration: pre-5.5 sheet-created weekly events stored 0–6, and
  backups before 1.5.0 are converted on import;
- Flutter folders untracked;
- docs archived and rewritten.

---

## Top 12 (fix these first)

| # | Finding | Why it's top |
|---|---|---|
| 1 | [CAL-1](#cal-1) Generated weekly workouts render one day late | Every onboarded user's plan is wrong |
| 2 | [CAL-2](#cal-2) Completing one occurrence completes the whole recurring series | Every generated event is recurring |
| 3 | [NTF-1](#ntf-1)–[NTF-4](#ntf-4) Notifications: generated plan never scheduled, no recurrence, no permission prompt, actions are no-ops | Reminders effectively don't work |
| 4 | [DOM-1](#dom-1) Vegan/vegetarian/keto/paleo diet choice has no effect | Vegans get chicken & salmon |
| 5 | [DOM-2](#dom-2) Hebrew content → no isolation exercises in any workout | Hebrew is the default |
| 6 | [DATA-1](#data-1) Editing a meal template drops all food changes | Silent data loss |
| 7 | [DATA-2](#data-2) Meal event sheet drops food edits | Silent data loss |
| 8 | [DATA-3](#data-3) Every edit resets favorite / origin / createdAt / sourceEventId | Silent data loss, cascades into DATA-4 |
| 9 | [DATA-4](#data-4) Dashboard/Analytics total meals by `createdAt`, not meal date | Wrong nutrition totals |
| 10 | [WO-1](#wo-1) No way to enter actual reps/weight; logged sets can't be edited | Workout history is fiction |
| 11 | [SET-1](#set-1) Seeding keyed on "foods exist" — re-onboarding / crash mid-seed never regenerates | Stale or empty plan forever |
| 12 | [DOC-1](#doc-1) ISSUES.md marks ~12 Swift-unimplemented items as Fixed | `/status`, `/my-status` report false health |

---

## 1. Calendar & scheduling

<a id="cal-1"></a>**CAL-1 · High · ✔** — `WK/WellnessStores/CalendarStore.swift:46` vs `WK/WellnessDomain/CalendarScheduleGenerator.swift:68-80`
The generator stores `recurrenceDays` as Calendar weekdays (1-7, 1 = Sun). The store compares them against `weekday - 1` (0-6).
→ A workout generated for Sunday (1) matches Monday; every generated weekly event shows a day late after its first occurrence. Listed as ROADMAP Epic O "O-bug-2", not in ISSUES.

<a id="cal-2"></a>**CAL-2 · High · ✔** — `WK/WellnessStores/CalendarStore.swift:83-90` (UI: `CalendarScreen.swift:40`, `MealsScreen.swift:14-26`)
`completeEvent` sets `status = .completed` on the series row and cancels its notification.
→ Tick today's "Breakfast": every past/future day shows it struck through, it never appears as Planned again, reminders stop for good. Planned-workout list and dashboard counts drop it. #59 fixed the same class for snooze only.

**CAL-3 · Med** — `CalendarScreen.swift:44-49`, `EventSchedulingSheet.swift:85-89`
Deleting from one day deletes the whole recurring series — no confirmation, no "this occurrence only".

**CAL-4 · Med** — `CalendarScreen.swift:238-257`, `DashboardScreen.swift:5-18`
Events are de-duplicated by `type|title`.
→ Two "Gym" events on the same day show once, and the hidden one can't be edited. Also collapses generated meal slots that reuse a template name (`pool[i % pool.count]`).

**CAL-5 · Med** — `CalendarScreen.swift:167, 66`, `EventSchedulingSheet.swift:141`
Tapping a day stores midnight, so a new event defaults to 00:00 and its reminder fires at midnight.

**CAL-6 · Low** — `EventSchedulingSheet.swift:671-681`
Editing an event rebuilds it without `completedAt`, `customInterval` or `recurrenceEndDate`. A `.custom` event (possible via backup) then appears only on its first day, and the picker has no `.custom` tag.

**CAL-7 · Low** — `CalendarStore.swift:52-53`
Monthly recurrence compares the exact day-of-month.
→ A Jan 31 event never appears in Feb/Apr/Jun/Sep/Nov. regr #19.

**CAL-8 · Low** — `CalendarScreen.swift:135, 148`
`ForEach` duplicate IDs: weekday header on `veryShortWeekdaySymbols` (S,M,T,W,T,F,S), and `nil` padding cells.

**CAL-9 · Low** — `WK/WellnessDomain/CalendarScheduleGenerator.swift:99-103`
Meal events are paired with templates by index, not by slot.
→ If the meal generator skips a slot, every title shifts ("Lunch" at 08:00). IF 16:8 slot labels also disagree between calendar and templates.

**CAL-10 · Low** — `CalendarScheduleGenerator.swift` `buildWorkoutEvents`
Physio templates are generated per injury but never scheduled; slots only draw from `main[i % count]`.

## 2. Notifications, widgets, Live Activities, intents

<a id="ntf-1"></a>**NTF-1 · High · ✔** — `App/SetupCoordinator.swift:98-100`
The onboarding schedule is inserted via `insertScheduledEvent` directly, bypassing `CalendarFeatureStore.addEvent`, which is the only place `scheduleNotification` runs.
→ No generated event ever notifies. regr #7.

<a id="ntf-2"></a>**NTF-2 · High** — `WK/WellnessServices/NotificationScheduler.swift:84-85, 99-105`
`scheduleEvent` schedules only `event.scheduledAt`, once, and returns if it's in the past. There is no recurrence expansion.
→ A daily event created yesterday never fires again. regr #6/#7 (Flutter expanded up to 16 occurrences within the 64 cap).

<a id="ntf-3"></a>**NTF-3 · High** — `NotificationSettingsScreen.swift:139-141`
`requestAuthorization` is only called when the Notification Settings screen appears.
→ A user who never opens that screen stays `.notDetermined` and gets nothing.

<a id="ntf-4"></a>**NTF-4 · High · ✔** — `App/AppDelegate.swift:46-95`
Every action/tap posts a `NotificationCenter` notification (`.notificationMealApprove`, `WorkoutStart`, `SleepStart`, `SleepStop`, `Tapped`). Nothing observes any of them, `meal_remove` hits `default: break`, and `AppRouter` is never instantiated.
→ Approve, Start Workout, Start/Stop Sleep and tapping the body all do nothing beyond opening the app. regr #4/#58/#60/#61/#62/#69.

**NTF-5 · High** — `AppDelegate.swift:55-63`, `NotificationScheduler.swift:139-141`
Snooze calls `showImmediate` (`trigger: nil`). The "Snoozed" banner fires at once, no delayed reminder is ever scheduled, and it carries no actions. regr #59.

**NTF-6 · Med** — `NotificationSettingsScreen.swift:118-127`, `CalendarStore.swift:62-107`
Pref changes don't cancel or reschedule pending requests, and there's no reschedule on launch or foreground (no `scenePhase` anywhere). Turning meal reminders off leaves them firing. regr #8/#69.

**NTF-7 · Med** — `BackupService.swift:123`, `App/WellnessApp.swift:99`, `App/UITestSupport.swift:90`
`deleteAllScheduledEvents` and `deleteAllData` never cancel pending notifications, so deleted events keep firing.

**NTF-8 · Low** — `NotificationScheduler.swift:84-85`, `CalendarStore.swift:99`
- If the event is in the future but event time minus lead time has passed, nothing is scheduled.
- Quiet hours are checked against `scheduledAt`, not the fire date.
- Quiet-hours notifications are dropped, not deferred.

**NTF-9 · Low** — `NotificationScheduler.swift:35-66, 185-199`, `AppDelegate.swift:60, 101-106`
Titles, bodies and action buttons are hardcoded English with emoji. `NotificationAction` enum is unused. regr #30/#56.

**NTF-10 · Low** — `NotificationScheduler.swift:92`, `App/Wellness.entitlements`
`.timeSensitive` is set without the time-sensitive entitlement, so it silently degrades.

**WID-1 · Med · ✔** — `WK/WellnessServices/WidgetSnapshot.swift:86-90`, `project.pbxproj` widget target (~620-660)
The widgets have no data pipeline:
- `WidgetSnapshotStore.save` has no call site.
- Nothing calls `WidgetCenter.reloadTimelines`.
- The widget target has no `CODE_SIGN_ENTITLEMENTS`/App Group, so on device it can't read `group.com.matan.wellnessx123`.

→ All 7 widgets permanently show the empty state. STATUS/CHANGELOG/REPO_GUIDE claim they shipped (and say 9 widgets).

**WID-2 · Med** — `Widgets/*LiveActivity.swift`, `App/Resources/Info.plist`
No `Activity.request` anywhere and no `NSSupportsLiveActivities`, so the Workout and Sleep Live Activities never appear.

**WID-3 · Med (latent crash)** — `Widgets/WorkoutLiveActivity.swift:28, 51, 87`
`Text(timerInterval: Date.now...restEnd)` traps when `restEnd` is in the past.

**WID-4 · Low** — `Widgets/TodayWidget.swift`, `LockScreenWidgets.swift`, `WeekWidget.swift:45, 63`
Once wired:
- no check that `updatedAt` is today, so yesterday's kcal would show after midnight;
- WeekWidget hardcodes Sunday-first English labels (regr #17);
- no `.widgetURL`;
- widget strings aren't localized.

**INT-1 · Med** — `WK/WellnessServices/AppIntents/WellnessIntents.swift:13-53`
Every `perform()` is an empty `.result()`.
→ "Log Body Weight 82" reports success and records nothing. The other three intents open the app without routing.

## 3. Persistence & data integrity

<a id="data-1"></a>**DATA-1 · High · ✔** — `WK/WellnessStores/MealStore.swift:151-154`, `WK/WellnessPersistence/SwiftDataStore.swift:226-231` (UI `MealTemplateEditorScreen.swift:133-143`)
`updateMealTemplate` writes header fields only; there's no item diffing like `updateMeal`/`WorkoutFeatureStore.updateTemplate`.
→ Add, remove or re-amount a food in an existing meal template, save: every item change is lost. InMemoryStore replaces the whole struct, so the tests can't see this.

<a id="data-2"></a>**DATA-2 · High · ✔** — `WK/WellnessUI/Screens/Calendar/EventSchedulingSheet.swift:643-688` (foods UI 478-515)
The meal-event sheet lets you add, delete and resize foods, but `save()` never writes `templateItems`.
→ All food edits vanish on Save.

<a id="data-3"></a>**DATA-3 · High** — `SwiftDataModels.swift:95-99, 170-174, 293-297` (`SD*.apply` overwrites all fields). Callers:
- `MealEditorScreen.swift:103-111` → `createdAt` and `loggedAt` become now, `sourceEventId` becomes nil (unlinks from event, breaks #57 dedup), DatePicker time discarded (edit shows 00:00).
- `MealTemplateEditorScreen.swift:133-143` → un-favorites, `origin` becomes `.user`.
- `WorkoutTemplateEditorScreen.swift:292-301` → same, plus `customRest` dropped.
- `EventSchedulingSheet.swift:661-668` → saving *any* workout event (even a time change) un-favorites its template. It also keeps `origin: .generated` after exercise edits, so a later regeneration deletes the user's edits.
- `AddSleepSheet.swift:92-98` → `sourceEventId` dropped.

regr #64/#65.

<a id="data-4"></a>**DATA-4 · Med · ✔** — `SwiftDataStore.swift:194-199` (InMemory `:45-47` matches); used by `DashboardScreen.swift:95` and `AnalyticsFeatureStore`
`mealsInRange` filters on `createdAt`, not the meal's `date`.
→ Log yesterday's dinner today (or edit any old meal, per DATA-3) and it counts in today's Dashboard and Analytics, while the Meals tab shows it under yesterday.

**DATA-5 · Med** — `SwiftDataStore.swift:143-148, 375-380, 453-457, 494-498`
`recent*` queries set `fetchLimit` before filtering tombstones in memory, and `purgeTombstones` has no caller, so tombstones accumulate forever.
→ Delete 6 of your last 20 workouts and only 14 show. Sleep's 30-row window feeds "last night" and the 7-night average.

**DATA-6 · Med** — `MealStore.swift:28-33`, `MealsScreen.swift:170`, `MealEditorScreen.swift:14`
`MealFeatureStore.selectedDate` is fixed at init and never rolls over at midnight. "New Meal" ignores the date selected on screen.
→ Overnight suspend, then log from a template → filed under yesterday. Select yesterday, add a meal → it lands today.

**DATA-7 · Med** — `MealsScreen.swift:113-123`
"Log meal" from a planned event sets no `sourceEventId` and doesn't complete the event, so it can be logged repeatedly. regr #57/#64.

**DATA-8 · High (latent — no callers yet) · ✔** — `WK/WellnessPersistence/WellnessContainer.swift:58-62`
`destroyViewingStore` deletes `X.store.shm`/`.wal`. SQLite's sidecars are `X.store-shm`/`-wal`. The test creates the wrong names itself, so it passes vacuously.
→ When the trainer switches clients, the previous client's WAL stays on disk (plan §9.2 privacy breach).

**DATA-9 · Med** — `App/WellnessApp.swift:25-26`, `WellnessContainer.swift:15-21`
There's no `VersionedSchema`/`SchemaMigrationPlan` and no upgrade test (plan T1a requires both and marks T1a done), plus `try! WellnessContainer.create()`.
→ Any non-lightweight schema change is a launch crash loop.

**DATA-10 · Low** — `App/WellnessApp.swift:29, 132`
Two `SwiftDataStore` instances (two contexts) on one container, so seeder writes and feature-store reads can go stale against each other.

**DATA-11 · Low** — every `save()` in Meals/Sleep/Settings/Workouts/Calendar; `MealStore.swift:88-91`
Errors are `try?`-swallowed and the sheet dismisses anyway. `deleteMeal` removes the row optimistically and never restores it on failure. Feature-store `load()` does `catch {}`.

**DATA-12 · Low (Likely)** — `MealEditorScreen.swift:69`, `FoodEditorSheet.swift:96`, `MealTemplateEditorScreen.swift:68`, `WorkoutSessionScreen.swift:509-516`
No in-flight guard, so a double tap creates duplicate meals/foods/templates or two sets with the same `orderIndex`.

## 4. Sync engine (trainer platform, latent until backend exists)

**SYNC-1 · High (latent)** — `WK/WellnessSync/SyncCursor.swift:36-38`
`effectiveFloor = min(highWatermark, snapshotXmin - 1)` mixes a Postgres txid with a `server_seq` value.
→ With real magnitudes it never rewinds (the lost-write bug §2.6 exists to prevent), or it pins and livelocks paging. `pendingKeys` is replaced instead of unioned, and nothing reads it.

**SYNC-2 · Med (Likely)** — `MergeResolver.swift:56, 91-93`, `Outbox.swift:69`
LWW compares raw `Date`s, but Postgres keeps microseconds.
→ A device's own echo loses by under 1µs, so the result is `.keepLocal`, causing an endless re-push. Normalize at the envelope boundary.

**SYNC-3 · Low** — `SyncDependencyOrder.swift:13-36`
Parent tombstones apply before child tombstones, contradicting its own header and §2.6.

**SYNC-4 · Low** — `MergeResolver.swift:91-105`
The final tiebreak compares only `payload`, so `wins` isn't antisymmetric for records differing only in `deletedAt`/`origin`/`ownerId`/`occurredOn`. Devices can diverge permanently.

**SYNC-5 · Low** — `Outbox.swift:66-72`
`acknowledge` orders by `updatedAt`, not an enqueue generation, so a backward clock step drops the newer edit.

**SYNC-6 · Low** — `SwiftDataStore.swift:566-569`
The hard-delete import path creates no tombstones, and destroys the ones D32's "N previously deleted" count needs.

## 5. Setup, onboarding, content language

<a id="set-1"></a>**SET-1 · High** — `App/SetupCoordinator.swift:21-22, 38-100`, `OnboardingScreen.swift:356`, `App/WellnessApp.swift:68-72`
Seeding runs only if the foods table is empty, and every write is `try?`. `hasProfile` flips before generation.
- The app shows the shell with no plan for a moment; the #103 spinner is never seen.
- Killed mid-seed → never seeds templates or schedule again.
- Delete Profile and re-onboard → the old plan and old `prefs.*Goal` values stay.

regr #103.

**SET-2 · Med** — `OnboardingScreen.swift:25, 321`, `SetupCoordinator.swift:93-100`
The "Generate schedule" toggle is never read; the calendar is always built. (ROADMAP O-bug-1.)

**SET-3 · Med** — `SetupCoordinator.swift:26-35`, `Preferences.swift:19-23`
`contentLanguage` defaults to `.english` when unset, so an explicit English choice can't be told apart from "unset".
→ Pick English on a Hebrew device and you get Hebrew content.

**SET-4 · Med** — `WK/WellnessUI/Screens/Settings/LanguageSettingsScreen.swift:18-44`; `ContentLanguageService.swift` has no call sites
The screen is labelled "Content Language" but only changes `AppleLanguages` (the UI language). Nothing is regenerated. It pops a "restart" alert that calls `exit(0)` (App Store risk). `onAppear` likely triggers `onChange` and shows that alert on every visit. regr #107.

**SET-5 · Med** — `ProfileSettingsScreen.swift:141-146, 168-181`
Profile save recomputes targets but never regenerates templates or the schedule (3→5 training days, or switching to vegan, changes nothing). Delete Profile deletes only the row, despite a warning that it resets generated content.

**SET-6 · Med (latent)** — `ContentRegenerationService.swift:41-42, 57, 72`, `ContentLanguageService.swift:65-104`
Once wired:
- Regeneration re-inserts templates under new UUIDs without remapping event `templateId`s, leaving dangling IDs and old-language titles.
- Favorites on generated templates are lost.
- Relabeling overwrites user renames and notes on starter foods and exercises.

**SET-7 · Med** — `OnboardingScreen.swift:112-123`, `ProfileSettingsScreen.swift:46-56`
Weight is free text with no range check and no lb option. 0 or 900 is accepted and fed into BMR/TDEE and macros.

**SET-8 · Low** — `OnboardingScreen.swift:52`
There's no way back from step 0 to StartPathScreen (`start_path` persists), although that screen says the choice isn't irreversible.

**SET-9 · Low** — `OnboardingScreen.swift` vs `LanguageSettingsScreen`
Onboarding sets `content_language` but not `AppleLanguages`; Settings does the reverse. The coupling is inconsistent.

**SET-10 · Low (DEBUG)** — `App/WellnessApp.swift:57-71`
`--demo-seed` on a device with a profile races `seedIfNeeded` against `deleteAllData`, producing duplicate plans.

## 6. Domain logic (nutrition & program generation)

<a id="dom-1"></a>**DOM-1 · High · ✔** — `WK/WellnessDomain/ProfileFit.swift:43-44`
The diet filter only acts on `dietType == "herbivore"`, which nothing produces. The UI emits vegetarian/vegan/pescatarian/keto/paleo.
→ Vegans get "Chicken, Rice & Broccoli" and "Salmon & Sweet Potato". The golden corpus (`young_male_muscle_gym5_veg`) bakes this in.

<a id="dom-2"></a>**DOM-2 · High · ✔** — `WK/WellnessDomain/WorkoutTemplateGenerator.swift:19-22, 303-307`
`isolationFor` matches English muscle literals ("Chest"), but Hebrew content stores "חזה".
→ Every Hebrew user gets compound-only sessions. Push/Pull days pad with arbitrary exercises (possibly Cardio or Rehab rows). regr #109. Violates "never key a lookup on a stored name".

**DOM-3 · Med** — catalog `starter_exercises.json` id 8 "Squats"; `WorkoutTemplateGenerator.swift:81-89`, `ProfileFit.swift:61`
Squats is `kg`/`squatPattern` with equipment `[barbellRack, bodyweight]`.
→ Bodyweight-only users get "Squats 4×8 @ 35 kg". Bulgarian Split Squat (87) and Single-Leg RDL (80) prescribe dumbbell loads to users without dumbbells.

**DOM-4 · Low** — `MealPortionSolver.swift:168-170`
Produce (banana, apple) is appended after solving and not counted, so a day comes out about 200–300 kcal over target.

**DOM-5 · Low (Likely)** — `SetupEngine.swift:20-29`
Unknown activity keys silently become 1.2. Legacy keys (`moderately_active`, …) → TDEE about 23% low. The golden activity coverage is vacuous for the same reason.

**DOM-6 · Low** — `MealTemplateGenerator.swift:93-95`
Recipes are resolved by English food name. The catalog duplicates "Pasta" (17, 134), "Pita Bread", "Hamburger" and "Chicken McNuggets", and Dictionary order is random.
→ Non-deterministic regeneration.

**DOM-7 · Low (Likely)** — `MealPortionSolver.swift:118-123, 160-161`
Weights `1/target²` have no zero guard. A zero target gives NaN amounts; currently only unreachable because carbs are kept at 50 g or more.

**DOM-8 · Low** — `WK/WellnessModels/UserProfile.swift:3`
Synthesized Codable with no `decodeIfPresent` defaults, so an older or newer backup profile throws (see BAK-3).

**DOM-9 · Low** — `FoodNutritionMath.swift:112`
`Int(value)` traps on ±inf or huge values (e.g. a parsed "1e309").

**DOM-10 · Low** — `ProfileFit.swift:65`
`equipment.first!` taken from a Set makes the failure detail non-deterministic.

**DOM-11 · Low** — catalog
- **Sesame:** no allergen tag or `FoodTag` case, although Tahini, Hummus, Halva, Sesame Seeds and Sabich contain it. Sesame is a top allergen in Israel.
- **Jump Rope (92):** `isolation` pattern with `compound` mechanic.

**Latent — the analytics domain stack is dead code** (`AnalyticsView`, `Insights`, `GoalScoring`, `StrengthProgress`, `Aggregators`, `MetricSeries`, `DateHelpers` have no callers). These bugs would ship on wiring:
- `AnalyticsView.swift:71-77` — sleep quality keyed by raw `day`, not `startOfDay`.
- `StrengthProgress.swift:5, 31-48` — e1RM is taken only from the heaviest set (100×1 beats 90×10), and a 0-rep set counts as a PB. Ties at `:84-89` and `Insights.swift:35` are non-deterministic.
- `AnalyticsModels.swift:142` — sleep is always applicable, so non-sleep-trackers never get a perfect day, and `sleepDebt` fires.
- `Insights.swift:64-72` — `volumeDrop` compares a partial bucket to full ones. `:90-96` — can report the "other" bucket and never reports 0-set muscles.
- `MetricSeries.swift:43-44, 78-83` — traps when window ≤ 0; `tailAverage(0)` returns NaN.
- `DateHelpers.swift:5` — the static Calendar snapshots the time zone at first use.

## 7. Workouts UI

<a id="wo-1"></a>**WO-1 · High · ✔** — `WK/WellnessUI/Screens/Workouts/WorkoutSessionScreen.swift:305-329, 661-685`
"Complete set" always logs the prescription or the previous set; there's no input for the reps and weight actually lifted. `updateSet`/`deleteSet` exist, but no screen calls them.
→ 8×55 kg performed is recorded as 10×60 kg, uncorrectable. This poisons FR-1 progression and PRs.

**WO-2 · High** — `ExercisePickerSheet.swift:124-139`, `WorkoutSessionScreen.swift:552-570`
- Quick Workout "add exercise" inserts N sets that are already *completed*, so the exercise shows "Exercise complete" before lifting.
- The picker is only reachable from the empty state, so a second exercise can't be added, and template sessions can never add one.

**WO-3 · Med** — `WorkoutSessionScreen.swift:81-84, 632-651`
The rest timer is tick-based with no end date:
- it freezes after a tab switch;
- it pauses in the background;
- nothing alerts when rest ends (`showRestTimerNotification`, `rest_timer_beep.wav` and the rest-sound prefs are unused, and the wav isn't in the pbxproj).

regr #69.

**WO-4 · Med** — `WorkoutStore.swift:46-52`, `WorkoutsScreen.swift:37, 76, 122`
`startSession` doesn't guard against an already-open session. Two sessions can be open; the older one never ends and is invisible. regr #61.

**WO-5 · Med** — `WorkoutsScreen.swift:35-41`
Starting a scheduled workout sets no `sourceEventId`, finishing doesn't complete the event, and a template-less event has no Start at all. regr #57/#60.

**WO-6 · Med** — `WorkoutSessionScreen.swift:99, 111-121`, `ExerciseLibraryScreen.swift:25`, `SwiftDataStore.swift:294-298`
Deleting an exercise (soft delete, no confirmation, no cascade) leaves `currentExercise` nil, and the empty state hides prev/next.
→ The session is stuck; if it was exercise #1 the template is unreachable. Templates and history show "unknownExercise". regr #10.

**WO-7 · Med (Likely)** — `WorkoutTemplateEditorScreen.swift:113-121`
`.task` reloads from the store on every appear, so a tab switch wipes unsaved edits.

**WO-8 · Med** — `WK/WellnessUI/L10n.swift:30-37`, `ExerciseEditorSheet.swift:34-38, 119`
`weightUnitLabel` maps "bw", but the catalog uses "bodyweight" (61), "band" (15) and "min" (5), so the raw English shows in Hebrew. The editor's unit and muscle pickers show no selection for seeded exercises (the muscle list uses lowercase keys vs display text).

**WO-9 · Low** — `WorkoutSessionScreen.swift:18`
Resume always opens exercise 1.

**WO-10 · Low** — `WorkoutSessionScreen.swift:172, 690`
Rest rows count toward progress, so the bar never reaches 100%. "Add rest" does nothing in a session.

**WO-11 · Low** — `WorkoutTemplateEditorScreen.swift:138, 217`, `EventSchedulingSheet.swift:295, 374`
The weight label is hardcoded "kg" even for lb exercises.

**WO-12 · Low** — `WorkoutSessionScreen.swift:439`, `WorkoutTemplateEditorScreen.swift:138`
`%.0f` shows 22.5 kg as "22".

## 8. Meals, sleep, settings, analytics UI

**UI-1 · High · ✔** — `WK/WellnessUI/Screens/Settings/BackupSettingsScreen.swift:43-57`
Export and Import say "future update". The confirmed "Delete Everything" button (under a "cannot be undone" warning) is an empty closure. `BackupService` is fully built but has no UI caller. regr #3/#71; ROADMAP A5 says done.

**UI-2 · Med · ✔** — `WK/WellnessUI/Screens/Sleep/AddSleepSheet.swift:11-16, 76`
The defaults are bed 23:00 today and wake 07:00 today (wake before bed), so Save is disabled and the duration shows "0.0" until the user moves bedtime to yesterday.

**UI-3 · Med · ✔** — `WK/WellnessUI/Screens/Meals/FoodSelectorSheet.swift:185-192` (FoodRow, also FoodCatalogScreen)
`Int()` on per-ml values means all 22 per-ml foods (milk, drinks) show "0 kcal/ml" and 0 g macros.

**UI-4 · Med** — `FoodNutritionMath.swift:57-64, 83-87` (used in `FoodSelectorSheet.swift:89, 185`, `MealEditorScreen.swift:138`, `MealTemplateEditorScreen.swift:103`, `EventSchedulingSheet.swift:527`)
Unit labels are raw English ("150 g", "2 slice", "/piece"). `localizedUnit` exists but is never called.

**UI-5 · Med** — `AppearanceSettingsScreen.swift:4`
`accentColorHex` is stored but never read, so picking an accent does nothing.

**UI-6 · Med (Likely)** — `AnalyticsScreen.swift:41-45`
Range changes spawn uncancelled Tasks, and the store assigns 4 arrays across awaits.
→ Year→Week quickly shows year data under "Week".

**UI-7 · Low** — `AnalyticsScreen.swift:42-43, 60-64, 95`, `AnalyticsStore.swift:39`
- The range starts at now−N days, not start of day, so "week" spans 8 calendar days.
- `AnalyticsRange.bucket` is unused, so Year draws 365 bars.
- Body weight ignores the range.
- Averages divide by days-with-meals.
- "Total sets" includes incomplete sessions.

**UI-8 · Low** — `DashboardScreen.swift:88`
`todayStart.addingTimeInterval(86400)` is not DST-safe. regr #42.

**UI-9 · Low** — `MealsScreen.swift:281, 303, 331`, `L10n.swift:78-80`, `FoodSelectorSheet.swift:104-107`
`Int()` truncates per row, so the day total ≠ the sum of the rows shown.

**UI-10 · Low** — `DashboardScreen.swift:126-136`
Shows "2000 / 850 kcal" (target/consumed); the convention is consumed/target. `@State` range data is only reloaded on timeframe change; there's no foreground or midnight refresh.

**UI-11 · Low** — validation: `FoodSelectorSheet.swift:84, 112`, `MealEditorScreen.swift:70`, `FoodEditorSheet.swift:97`, `AddSleepSheet.swift:76`, template/exercise/event editors
- A 0 g amount adds an item.
- Whitespace-only names pass `isEmpty`.
- Sleep has no max duration and accepts future times.

**UI-12 · Low** — `AboutScreen.swift`
Hardcoded "Version 1.0"; should read `CFBundleShortVersionString`.

## 9. Localization, RTL, accessibility

**L10N-1 · Med** — hardcoded English in the Hebrew UI:
- `"%.1fh"`: `SleepScreen.swift:95, 108, 153`, `ClientChartsView.swift:433`, `SampleClientData.swift:485` (the `hoursShort` key exists).
- `": N min"`: `NotificationSettingsScreen.swift:55, 61, 67`; each stepper also reuses its toggle's label.
- `"\(sec)s"`: `ExercisePickerSheet.swift:96` (`secondsAbbrev` exists).
- `"%+.1f kg"`, `"%.1f kg"`, `"%.0f g"`, `"ml"`: `TrainerRosterScreen.swift:443`, `ClientDetailScreens.swift:144, 214-235`.
- Plus WO-8, UI-4 and NTF-9.

**L10N-2 · Low** — `MealsScreen.swift:219`, `MealTemplatesScreen.swift:112`
"N Foods" / "N items" have no plural variants.

**L10N-3 · Low** — `AnalyticsScreen.swift:62-63, 131-132, 178-179, 233-239`
Chart `.value("Date"/"Calories"/…)` labels are English, and there are zero accessibility modifiers on charts. regr #73.

**RTL-1 · Low** — `WorkoutSessionScreen.swift:497`, `CalendarScreen.swift:95-104`
- The "Next exercise" button uses `arrow.right`, which doesn't mirror.
- The month swipe isn't mirrored for RTL.

regr #108.

**A11Y-1 · Low** — icon-only buttons with no labels:
- WorkoutSessionScreen: stop (53), chevrons (267, 278), rest ± (384, 404)
- WorkoutsScreen toolbar (130-140)
- Calendar "+" and month chevrons

Calendar day cells expose only the number (no selected/today state, no event summary).

## 10. Backup / preferences

**BAK-1 · High (unreachable until UI-1 is wired)** — `BackupService.swift:93-94`
`as! [String: Any]` crashes on any non-backup JSON.

**BAK-2 · High (unreachable yet)** — `BackupService.swift:108, 123-124`
All events are hard-deleted even when the backup has no `scheduledEvents` key, and `version` is never read.
→ Restoring a pre-1.2.0 export wipes the calendar. regr #3.

**BAK-3 · Med (unreachable yet)** — `BackupService.swift:110-130`
The import isn't atomic: per-row saves, events deleted before the profile decodes, strict `UserProfile` Codable (DOM-8).
→ A half-restored DB.

**BAK-4 · Med** — `BackupService.swift:227-235, 254-258, 373-417`
`isFavorite` isn't exported for meal or workout templates, so restoring over existing data resets every favorite.

**BAK-5 · Med (Likely)** — `Preferences.swift:142-175`
`encodeAll` exports all of `dictionaryRepresentation()`, including global `AppleLanguages`/`AppleLocale`/`AppleKeyboards`. Restoring pins those into the app domain. This already runs on every DEBUG demo seed via `verifyBackupRoundTrip`. regr #71.

**BAK-6 · Low** — the ISO formatter lacks `.withFractionalSeconds`; `is Bool` matches NSNumber 0/1; import is O(N²) because `findIncludingTombstoned` scans the full table per row.

## 11. Trainer platform

**TR-1 · High (latent) · ✔** — `TrainerRosterScreen.swift:102, 171`, `SampleClientData.swift:90, 425-426`
The drill-down always falls back to `SampleRoster.dataset`, and `persona(for:)` returns `personas[0]` for unknown IDs.
→ Real clients would show Yossi K.'s fake data under their own name, with the "sample" banner hidden. `workoutsPerWeek`/`mealsPerDay` are also persona-derived.

**TR-2 · Med** — `CoachChange.swift:142, 154`
`overlay`/`isPending` require `deliverAt > now`, so a due-but-unapplied change vanishes from the trainer's view. That's the exact bug §2.1's overlay exists to prevent. Send-now changes are never overlaid. Multiple pending changes apply in array order, not `deliverAt` order. The test `overlayStopsAfterDelivery` locks this in.

**TR-3 · Med · ✔** — `ClientActivity.swift:93-98`
`daysSinceLastLog` counts 24 h periods from `.now`, ignoring the passed `now` and calendar days (`AdherenceCalendar.daysBetween` is unused).
→ Mis-flags disengagement. The test `stalenessIgnoresTheWindow` fails when run between 00:00 and 10:00.

**TR-4 · Med** — `SampleClientData.swift:136-216, 500-517`
`isFuture` is decided per day, so tonight's dinner and sleep count as logged in the morning and also appear under Upcoming. The results depend on time of day.

**TR-5 · Med** — `ActivitySeries.swift:177-182`, `ClientChartsView.swift:333, 344`
Chart selection snaps to the nearest `bucketStart`, but the bars span start→next.
→ Touching the right half of a bar selects the next bar. The scrub line sits on the edge, not the centre. The test `selectionSnapsToNearest` locks this in.

**TR-6 · Med** — `ActivitySeries.swift:88-100`
The first and last week/month buckets are partial but drawn as full, which creates false dips. The callout labels a partial week "d – d+6". Volume is summed while kcal is averaged.

**TR-7 · Med (latent)** — `ClientDetailScreens.swift:19`
`weeklyWorkouts` counts only `recurrenceDays.first` and drops events with empty days, so Mon/Wed/Fri shows as "1/week".

**TR-8 · Low** — `ActivityRange.swift:85`, `ActivitySeries.swift:96-100`
`DateInterval.contains` is end-inclusive (vs the half-open convention in #18), so a midnight item creates an extra bucket.

**TR-9 · Low · ✔** — `InviteCode.swift:59-64`
`wrongAttempts` isn't reset after the lockout expires, so one wrong code re-locks for 15 min.

**TR-10 · Low (Likely)** — `ClientChartsView.swift:341-381`
`onContinuousHover` sits on an empty, zero-size ZStack, so trackpad/Pencil hover never starts.

**TR-11 · Low (Likely)** — `ClientChartsView.swift:188-344`
The shared `selected` date draws scrub lines outside the sleep/weight plot areas (no clipping).

**TR-12 · Low** — `ClientChartsView.swift:74-76`
`hasAnything` ignores sleep and weight, so a sleep/weight-only client sees no charts.

**TR-13 · Low** — `TrainerRosterScreen.swift:232`
The ">1 day" rule checks `rangeKind != .day`, so a same-day custom range shows 1-column charts.

**TR-14 · Low** — `App/RootView.swift:35`, `SampleRoster.swift:15`, `InviteScreen.swift:17`
The trainer path and sample roster ship in Release (no `#if DEBUG`). The QR encodes `https://wellness.app/i/<code>`, a domain the project may not own.

**Plan divergences** (`docs/TRAINER_PLATFORM_PLAN.md`):
- **§8 / D17 — adherence:** it's blended into one lifetime rate rather than split per kind over 7 and 28 days. Weigh-ins can't be missed. "Disengaging" means 7 days without a log, not falling adherence.
- **§8 / §6.2 — time zone:** everything uses the trainer's device calendar, not the trainee's time zone.
- **§10 — superseded changes:** `ChangeSet.stage` marks the superseded copy locally and discards it (`CoachChange.swift:72-73`), so no superseded record exists.
- **§3.3 / §2.1 — deletions:** `CoachChange.after` is non-optional, so coach deletions can't be staged.
- **§5 — invite codes:**
  - no expiry, `max_uses` or collision handling;
  - a new code is minted on every InviteScreen visit, which will hit the 10/hour limit.
- **§8 — response metric:** weight slope only, `desiredDirection: -1` hardcoded, sleep goal hardcoded to 8.0.
- **D2 / D19 — trainer role:** it's a first-run path with no profile, so a trainer can't use the solo app.
- **§3.5 — capabilities:** `GrantedCapabilities(preset:capabilities:)` doesn't check `CapabilityInvariant.holds`.

## 12. Tests that can't fail / coverage holes

| ID | Where | Problem |
|---|---|---|
| TST-1 | `Tests/WellnessStoresTests` (all) | Run on `InMemoryStore`, which diverges from SwiftData: appends duplicates instead of upserting, children aren't normalized, no tombstones, no limit-before-filter. This is why DATA-1, DATA-5 and CAL-2 passed. |
| TST-2 | `Tests/WellnessPersistenceTests.swift:285` | Sidecar test creates the wrong file names itself (DATA-8). |
| TST-3 | `Tests/ParityTests/ParityTests.swift` | One BMR smoke test; the 11 golden files are never replayed, yet ISSUES and `parity/test_inventory.csv` mark 534 rows "covered-by-corpus". The corpus also encodes DOM-1, DOM-3 and DOM-5; regenerate it before replaying. |
| TST-4 | `NavigationRoutingTests` | `allRoutesProduceView` never calls `routeView`; `allTabsHaveTitleKey` is always true; `allTabCases` expects 5 tabs but 4 ship. |
| TST-5 | `SourceCodeLocalizationTests.allReferencedKeysExist` | The regex matches 0 of 318 call sites. The hardcoded-English checks skip any line containing `\(`, so they miss L10N-1. |
| TST-6 | `ScreenLocalizationTests` | Checks hand-written key lists, not what screens use (it requires `noMeals`, but the screen uses `noMealsLogged`). |
| TST-7 | `DeepScreenAuditTests` | `guard … else { return }` passes silently when a file isn't found; depends on the working directory. |
| TST-8 | `LocalizationParityTests.swift:71` | The format-specifier regex misses `%.1f`. |
| TST-9 | `TrainerDomainTests:180, 669, 842` | They lock in TR-2 and TR-5, and TR-3's test is time-of-day flaky. |
| TST-10 | `UITests/WellnessE2ETests.swift:180, 200, 286` | `buttons.element(boundBy: 0)` always exists; the `.exists` check sits on a lazy List's unrendered section; the O/0, I/1 folding comment is untested ("ABC123"). |
| TST-11 | coverage | **Zero tests** for FoodNutritionMath, MealPortionSolver, MealTemplateGenerator, WorkoutTemplateGenerator (esp. Hebrew), ProfileFit diets, CalendarScheduleGenerator, NotificationScheduler, AppDelegate routing, ContentLanguageService, SetupCoordinator, WidgetSnapshot, or any store/screen save round-trip. `backupRoundTrip` compares row counts only. CatalogTests doesn't check ID or name uniqueness, or unit/equipment consistency. |

## 13. Documentation bugs

<a id="doc-1"></a>**DOC-1 · High** — `docs/ISSUES.md`
Marked Fixed or "port-forward", but not implemented in Swift: #3, #4, #7, #8, #10, #42, #57-62, #64, #65, #69, #71, #73, #91, #103, #107, #108, #109 (see the regr tags above).
- Totals are wrong: it says 91 fixed / 4 open; the table has 103 / 1 partly / 5 open, and triage 49/54 is really 50/53.
- Still marked open but done or obsolete: #31 (nameHe filled 235/235 and 115/115), #84 (describes a deleted Dart file), #49 (Android is gone), #51 (a cross-platform framing that no longer applies). These feed `/my-status` false "needs you" items.
- The header (`:3-11`) still describes Flutter, `rc`, 606 tests and CI.
- ROADMAP Epic O's O-bug-1/2/3 are real bugs and aren't in ISSUES.

**DOC-2 · High** — `docs/TESTING.md:1-97`
The whole document describes Flutter (`$FL test`, tags, `integration_test/`, `.fvmrc`). `swift test` and the 9 SPM targets are undocumented. Only 99-149 (XCUITest) is current.

**DOC-3 · High** — `docs/RELEASE.md`
Entirely Flutter-era:
- `flutter build ios`, `android/app/build.gradle`, `ios/Runner/…`, `.fvmrc`;
- version "1.0.0 (1)" (Info.plist says 2.0.0);
- an expired "build expires 2026-08-10";
- "69 seeded items" (the catalog has 235 + 115).

`/release` walks this file.

**DOC-4 · Med** — `docs/STATUS.md:24, 27, 41-52`, `CHANGELOG.md:35`, `TRAINER_PLATFORM_PLAN.md:1113`
- Test count says 265; it's 290 (+7 XCUITests).
- Key count says 1,207; it's 1,246.
- The shipped table header has 3 columns but the rows have 2.
- Widgets/LA claims are false (WID-1/2).
- The last ~10 commits (period filter, charts, callout, E2E suite) are missing from CHANGELOG, STATUS and SESSION.

**DOC-5 · Med** — `docs/REPO_GUIDE.md`
- `:13-24, 137` — says "seven modules"; there are 9 (WellnessSync and WellnessTrainer missing).
- `:21, 91, 100` — "915 keys"; it's 1,246.
- `:169` (also CHANGELOG:50, SWIFT_MIGRATION_PLAN:18) — iOS 26.0; it's actually iOS 18, a decision that's recorded nowhere.
- `:47, 54` — `SDFood`/`SDBodyWeight`; the real names are `SDFoodItem`/`SDBodyWeightEntry`.
- `:134-135` — the RootView and AppRouter roles are wrong; AppRouter is dead.
- `:11` — says Flutter lives on `rc`/`main`; it's on the `flutter` branch.
- The "Foundation only" Models claim is false (ActivityKit import).

**DOC-6 · Med** — `docs/ROADMAP.md` — **Fixed 2026-12-12:** rewritten as launch phases; the old file is `docs/archive/ROADMAP_2026-12.md`.
- Epics A–N are written against Riverpod, SharedPreferences and AppDatabase.
- `:827` calls Epic O "active", contradicting STATUS.
- `:853-856` says PR/progression analytics shipped, while FR-1 says they were never built (`StrengthProgress` is unused).
- `:376` misuses "Owner: me" on completed work.
- FR-2 duplicates Epic O.

**DOC-7 · Med** — `.claude/commands/`
- `status.md` and `big-status.md` run `flutter analyze` / `flutter test`.
- `review.md` and `plan.md` check for `AppLocalizations`, `Semantics`, `.select()` and widget+provider.
- `issue.md`, `my-status.md` and `big-status.md` assume an Owner column that doesn't exist (`**me**` is embedded in Status text).

**DOC-8 · Low** — structure:
- `CLAUDE.md` doesn't list ANALYTICS_PLAN, PLATFORM_UI_ARCHITECTURE or SWIFT_MIGRATION_PLAN.
- PLATFORM_UI_ARCHITECTURE is fully superseded.
- ANALYTICS_PLAN:4 points to a REPO_GUIDE section that doesn't exist.
- SWIFT_MIGRATION_PLAN:3 still says "no implementation until agreed"; its "CI green" gate was never met.
- TRAINER_PLATFORM_PLAN:114 has the dependency direction reversed; `:1084` uses the wrong field names.
- SESSION.md's 2026-08-09 entries are oldest→newest, with 6 same-day entries against the command's "replace" rule.

## 14. Repo & project config

| ID | Sev | Where | Issue |
|---|---|---|---|
| REPO-1 | High | `ios/`, `android/`, `macos/`, `lib/`, `.idea/` | **455 tracked Flutter files** re-added by WIP commit `baaf145`: Pods including an 8.3 MB sqlite3.c, `ios/.symlinks` with absolute `~/.pub-cache` links, `android/local.properties`. Nothing references them; the history lives on the `flutter` branch. ✔ |
| REPO-2 | Med | `parity/` | Still referenced: `Tests/ParityTests/golden` is a symlink into it. Move or delete it together with ParityTests, not on its own. |
| REPO-3 | Med | disk | `.dart_tool/` **31 GB** ✔, `build/` 2.8 GB, stale worktree 472 MB, `WellnessKit/.build` + `build` ~300 MB. All ignored and deletable. |
| REPO-4 | Med | `.claude/worktrees/confident-hodgkin-d3e4a1` | Detached at `7350369`, a commit on **no branch**. Confirm it isn't needed, then remove the worktree. The `.git` pack is 658 MB for ~6.5 MB reachable, so `git gc` afterwards. |
| REPO-5 | Med | `.gitignore` | No rules for `ios/ android/ macos/ **/Pods/ **/Flutter/ephemeral/ .idea/ *.log *.xcarchive *.ipa`. |
| REPO-6 | Med | toolchain pins | `.tool-versions` (flutter 3.22.2), `.fvm/fvm_config.json` (3.24.5) and docs (3.44.8) conflict, for a toolchain that's no longer used. |
| REPO-7 | Med | CI | No `.github/workflows`. The Swift CI promised in migration Phase 1 was never created, and the shared scheme's Test action runs only the UITests, not the package tests. |
| REPO-8 | Med | `Info.plist` + pbxproj | iPad (`TARGETED_DEVICE_FAMILY 1,2`) with portrait-only orientations and no `UIRequiresFullScreen`, which gets rejected (ITMS-90474). Also missing: `NSSupportsLiveActivities`, `ITSAppUsesNonExemptEncryption`, and a `PrivacyInfo.xcprivacy` (UserDefaults is a required-reason API). |
| REPO-9 | Low | versions | Hardcoded 2.0.0 vs 1.0 (widget), with no `MARKETING_VERSION`/`CURRENT_PROJECT_VERSION`. |
| REPO-10 | Low | pbxproj | `AccentColor` is missing. Foundation.framework is linked via a dangling `iPhoneOS26.0.sdk` path. Project-level `SWIFT_VERSION = 5.0`. UITests lack strict concurrency. No warnings-as-errors. |
| REPO-11 | Low | `App/Resources/Localizable.xcstrings` | Stale near-duplicate of the WellnessUI catalog (1,103 vs 1,246 keys). 709 of 1,246 package keys are unreferenced (Flutter carry-over). |
| REPO-12 | Low | branches | `main`/`rc`/`swift` stop at 2026-08-21. About 3,100 lines of non-trainer UI work (`baaf145`) exist only on `trainer-platform`, yet Epic O is meant to ship to `main` independently. |
| REPO-13 | Low | `.claude/settings.local.json` (ignored) | Allows `Bash(security find-generic-password *)`, i.e. keychain reads. Consider removing. |
| REPO-14 | Low | `App/SetupCoordinator.swift:28, 36` | `print` of preferred languages ships in Release. |

---

## Improvements (not bugs)

**Architecture / code**
1. **Make InMemoryStore behave like SwiftData, or run store tests on `WellnessContainer.create(inMemory: true)`.** This is the single highest-leverage change, since it hid DATA-1, DATA-5 and CAL-2.
2. **Stop overwriting on update.** Either `apply()` merges only editable fields, or editors start from the loaded model (`var m = existing; m.name = …`). This fixes DATA-3 everywhere.
3. **Per-occurrence state for recurring events:** completions and exceptions keyed by (eventId, date), rather than mutating the series row. Fixes CAL-2 and CAL-3 and enables "this occurrence only".
4. **Stringly-typed profile fields → enums** (`sex`, `goal`, `activityLevel`, `dietType`, `mealCountPerDay`, `trainingExperience`) with a legacy-key mapping. This is the root cause of DOM-1 and DOM-5.
5. **Language-independent keys everywhere:** muscle IDs for workout generation, catalog IDs for recipes. Covers DOM-2 and DOM-6.
6. **One notification pipeline:**
   - a `NotificationCoordinator` that owns scheduling for recurring events (capped at 64) and reschedules on launch, foreground and pref change;
   - AppDelegate forwards actions to it through a router, queuing cold-start actions until stores load.

   Covers NTF-1 to NTF-7.
7. **Replace the "foods exist" seed check with a `setupVersion` flag** written *after* generation succeeds, and keep `hasProfile` false until then. Fixes SET-1.
8. **Add a `VersionedSchema` + `SchemaMigrationPlan` now, before the first real migration.** Replace `try!` with a recovery screen. Use one shared ModelContext.
9. **Fix query performance:**
   - `find`/`findIncludingTombstoned` fetch the whole table; use `#Predicate { $0.uid == id }` with `fetchLimit 1`.
   - Put `syncDeletedAt == nil` in the predicates, which also fixes DATA-5.
   - Wire `purgeTombstones`.
10. **Split the large files and share components:**
    - `EventSchedulingSheet` (814 lines) duplicates the template editor's rows and pickers; there are 3 near-identical exercise pickers.
    - `WorkoutSessionScreen` (793 lines): extract a date-based `RestTimer` model, which also feeds the Live Activity.
11. **Surface save errors** instead of `try?` + dismiss. Add unsaved-changes guards to the template and event editors.
12. **Delete dead code:**
    - app: `AppRouter`, `CalendarTab`, `PlaceholderScreen`, `L10n.tr`, `.calendarSchedule`;
    - domain: `SetupEngine.mealDistribution`, `workoutScheduleDays` and `workoutSplit` (they contradict the real generators), `allPicked`, and the unused `ProfileFit` and `FoodNutritionMath` helpers.

    Or wire up the analytics stack for FR-1.
13. **Trainer charts:** compute `points` once per render (it's currently 10+ `series()` calls per frame), and stop generating a full dataset per roster `NavigationLink`. Show "—" instead of "100%" for an empty window, and replace the `meal.note == "offPlan"` sentinel with a real flag.
14. **Add fixed-`now` tests** (08:00, 23:30, DST day, Jan 31) for every date-logic path.

**Docs & process**
1. **Fix ISSUES.md truth first** (DOC-1): reopen the regressions as Swift issues, recount, drop "covered by corpus", and close #31/#84/#49.
2. **Rewrite TESTING.md and RELEASE.md for Swift.**
3. **Create `docs/archive/`** for PLATFORM_UI_ARCHITECTURE, ANALYTICS_PLAN, WELLNESS_APP_SPEC, SWIFT_MIGRATION_PLAN (completed), the Flutter-era CHANGELOG/SESSION sections, ISSUES #1-109 detail and ROADMAP Epics A–N. ISSUES (2,040 lines), CHANGELOG (1,156), SESSION (925) and ROADMAP (859) are all oversized. List the archive in CLAUDE.md.
4. **Update `.claude/commands/*` for Swift** (`swift test` + xcodebuild, SwiftUI review checks), and add a real Owner column or parse `**me**`.
5. **Add CI** `.github/workflows/swift.yml`: `swift test` plus an `xcodebuild build` for the app and widget; the XCUITests optionally nightly. Add the package test targets to the shared scheme.
6. **Clean the repo in one commit:** `git rm -r ios android macos lib .idea .tool-versions .fvm`, extend `.gitignore`, decide on `parity/`, remove the stale worktree, `.dart_tool` and old `build/`, then run `git gc`.
7. **Project config:**
   - `MARKETING_VERSION`/`CURRENT_PROJECT_VERSION` in both Info.plists;
   - a widget `.entitlements` with the App Group;
   - `NSSupportsLiveActivities`, `PrivacyInfo.xcprivacy` and `ITSAppUsesNonExemptEncryption`;
   - fix the orientations or drop iPad;
   - `SWIFT_VERSION = 6.0`.
8. **Record the iOS 18 deployment-target decision** in REPO_GUIDE.

---

## 15. Architecture review (2026-09-30)

A step back from individual bugs: design-level problems that will keep producing
the bugs above unless fixed at the root. Findings only.

### Verdict

The layering is sound:
- a clean module graph (Models → Domain → Persistence → Services → Stores → UI);
- `@ModelActor` persistence;
- `@MainActor @Observable` stores;
- a pure, testable domain.

The problems are mostly in **data modelling, time handling and the "who owns the truth" question**, not the module structure.

### Architecture

| ID | Sev | Finding | Root cause of |
|---|---|---|---|
| ARC-1 | High | **No relationships or indexes in the schema.** Children link to parents by string FKs (`SDMealItem.mealId`, …), with no `@Relationship` and no `#Index` on `mealId`, `date` or `scheduledAt`. Cascades, integrity and joins are all hand-written. | DATA-1, WO-6, N+1 reads (PERF-1) |
| ARC-2 | High | **Updates are "rebuild the value, overwrite every column".** Every editor constructs a fresh model and `apply()` copies all fields. There is no patch or merge semantics. | DATA-3 (favorites, links, `createdAt` lost) |
| ARC-3 | High | **Two sources of truth for "done".** A meal or workout is "done" if the *event* is completed **or** a *log* with `sourceEventId` exists, and the two are written independently. The event's completion should be *derived* from the existence of the linked log. | CAL-2, DATA-7, WO-5 |
| ARC-4 | High | **No civil-date type or injected clock.** Days are `Date`s at local midnight, mixing `Calendar.current` and `Calendar(identifier: .gregorian)`, and `Date()`/`.now` is called ad hoc (including in computed properties). Travel or a TZ change moves which "day" a record belongs to, and tests are time-of-day flaky. Needs a `LocalDate` (y-m-d) for day-keyed data, and a `Clock` dependency. | CAL-1, CAL-5, UI-7, UI-8, TR-3, TR-4, TR-8, DATA-6 |
| ARC-5 | Med | **Derived targets are persisted separately.** `Preferences.calorieGoal`/`proteinGoal` (UserDefaults) duplicate what `SetupEngine` derives from the profile, and they drift (SET-1, SET-5). Compute targets from the profile, and persist only explicit user overrides. | SET-1, SET-5 |
| ARC-6 | Med | **Stringly-typed domain.** `sex`, `goal`, `activityLevel`, `dietType`, `unit`, `primaryMuscle` and event `type` are `String`, and the UI and domain spell them differently. | DOM-1, DOM-2, DOM-5, WO-8 |
| ARC-7 | Med | **Errors vanish.** `try?` or `catch {}` in every store load and every save, with no `os.Logger`, crash reporting or user-facing error state. Field failures are undiagnosable. | DATA-11 |
| ARC-8 | Med | **The InMemory test double isn't the same store.** It is a separate implementation with different semantics, so tests validate the double (see TST-1). Test against in-memory SwiftData instead. | DATA-1, DATA-5, CAL-2 |
| ARC-9 | Low | **Two `ModelContext`s on one container** (App/WellnessApp.swift:29, 132), plus `try!` on container creation with no migration plan (DATA-9). | — |

### Sync-readiness (trainer platform)

| ID | Sev | Finding |
|---|---|---|
| SYN-A | High | Whole-row LWW on rows that hold **collections** conflicts. For example, the in-progress CAL-2 fix stores `completedOccurrenceDates: [Date]` on the event row. If the trainee completes Monday on one device and Tuesday on another, one completion is silently lost. Per-occurrence state should be its own record, keyed by (eventId, localDate). |
| SYN-B | High | Day-keyed data stored as a device-local-midnight `Date` will disagree between a trainer and a trainee in different time zones (plan §6.2 says the trainee's time zone). Same fix as ARC-4. |
| SYN-C | Med | Device-clock `updatedAt` decides LWW (SyncMetadata.swift:38-41). A trainee with a wrong clock wins or loses every conflict. Stamp on the server, or use a hybrid logical clock. |

### Performance

| ID | Sev | Finding |
|---|---|---|
| PERF-1 | Med | **N+1 reads.** `mealsInRange` → `mealWithItems` issues one fetch per meal, and `mealItems(byMealId:)` has no index. The Analytics Year view does roughly 1,000–1,500 fetches, each a table scan. |
| PERF-2 | Med | **Full-table scans.** `find`/`findIncludingTombstoned` fetch the whole table for every by-id read and every write, then filter with a dynamic `as? any SyncTracked` cast per row. Logging a set during a workout scans every set ever logged. |
| PERF-3 | Low | **Month-grid cost.** The month grid calls `eventsForDate` for each of 42 cells, and each call filters every event, runs recurrence math and de-duplicates, on every render. Precompute a `[LocalDate: [Occurrence]]` map once per month or data change. |
| PERF-4 | Low | **Unbounded loads.** `allScheduledEvents` and `allBodyWeightEntries` load whole tables into main-actor arrays on every `load()`. This is fine today, but it's the pattern that stops scaling first. |
| PERF-5 | Low | **Trainer chart recomputation.** `series()` is recomputed 10+ times per frame while scrubbing (see Improvement #13). |

### Security & privacy

| ID | Sev | Finding |
|---|---|---|
| SEC-1 | Med | **No privacy manifest** (`PrivacyInfo.xcprivacy`), although the app uses UserDefaults, a required-reason API. App Store upload gets rejected (ITMS-91053). Also listed under REPO-8. |
| SEC-2 | Med | **The planned backup export is plaintext health data** (weight, meals, sleep, profile) handed to the share sheet. Write it to a temp file with `.completeFileProtection`, delete it after sharing, and warn the user that the file isn't encrypted. `Preferences.encodeAll` also exports unrelated system keys (BAK-5). |
| SEC-3 | Low | **Default file-protection class.** The SwiftData store sets no protection class, so it uses the default (`completeUntilFirstUserAuthentication`). That is acceptable, because notification actions must write while the device is locked, but it should be a recorded decision. Consider an optional Face ID app lock for a health app. |
| SEC-4 | Low | **Lock-screen notification content** shows health activity. Consider `hiddenPreviewsBodyPlaceholder` per category. |
| SEC-5 | Low | **Release logging.** `print` of locale and preferred languages ships in Release (SetupCoordinator.swift:28, 36). Switch to `os.Logger` with `.private` interpolation. |
| SEC-6 | Low | **Trainer surface in Release builds.** Sample trainer data ships in Release (TR-14). The QR code encodes `wellness.app`, a domain the project may not own, which is a phishing/typosquat vector once it's printed on posters. Invite codes are client-minted, but the plan says the server mints them; the server must remain authoritative. |
| SEC-7 | Low | **`.claude/settings.local.json` allows keychain reads** (REPO-13). |

Checked and fine:
- Invite codes use the system CSPRNG (`Int.random`), with 32⁶ space and authenticated, rate-limited redemption (per plan).
- No arbitrary-load ATS exceptions, and no custom URL scheme to validate.
- Account deletion is planned (T0).

### Product correctness (health safety)

| ID | Sev | Finding |
|---|---|---|
| PROD-1 | High | **Minors get adult targets and fat-loss deficits.** Onboarding allows age 13–100 (OnboardingScreen.swift:98). Mifflin-St Jeor is an adult formula, and the fat-loss path applies up to a 750 kcal deficit to a 13-year-old. Either require 18+ or disable deficits and aggressive targets for under-18s. This is App Store health-app risk (Guideline 1.4.1). |
| PROD-2 | High | **No underweight guard.** A user with BMI < 18.5 can choose fat loss and receives a deficit. There is also no pregnancy question and no eating-disorder caution. |
| PROD-3 | Med | **Macro floors can exceed the calorie target.** The fat floor is `0.6 g × total body weight`, not lean mass. For heavy users on a low target, protein + fat floors exceed the target, carbs clamp to 0, and the displayed macros sum to more than the calorie goal (e.g. a 150 kg user at 1,200 kcal → about 1,290 kcal of macros). |
| PROD-4 | Med | **Binary sex only.** Sex is male/female, and anything not "male" gets the −161 female constant. |
| PROD-5 | Low | **Notifications need regular app launches.** Local notifications only exist if the app runs periodically (64-request cap, expanded on launch). A user who doesn't open the app for about two weeks silently stops getting reminders. Add a `BGAppRefreshTask` to top them up. |
| PROD-6 | Low | **No HealthKit** (out of scope per the migration plan). Sleep and weight are manual-only, which is the biggest adoption gap versus competitors. |

### Problems in the in-progress fixes (the worktrees, not yet merged)

| ID | Sev | Finding |
|---|---|---|
| FIX-1 | High | **Rescheduling wipes unrelated notifications.** `NotificationCoordinator.rescheduleAll` calls `removeAllPendingNotificationRequests()`, which also wipes pending **snooze** and **rest-timer** notifications. Every foreground reschedule cancels a snoozed reminder. It should cancel only event-occurrence identifiers (by prefix or category). |
| FIX-2 | High | **Completions stored as a list on the event row.** Per-occurrence completion is stored as `[Date]` (day-start in the device TZ) on the event row, which reintroduces ARC-4 and SYN-A. Use an `EventOccurrence` record keyed by (eventId, LocalDate), and derive "completed" from a linked log where one exists (ARC-3). |
| FIX-3 | Low | **English default for notifications.** `rescheduleAll(language: .english)` defaults to English, so any caller that forgets to pass the language schedules English notifications. Make the parameter required, or read it from preferences. |

---

## 16. Gap & alignment review (2026-09-30)

What the spec, the settings, the docs and the data model say is supported, versus what the Swift app actually does.
Sources:
- `docs/archive/WELLNESS_APP_SPEC.md` (§ Features);
- every `Preferences`/`NotificationPreferences` property, checked for readers;
- `AppRoute`/`AppShell`;
- CHANGELOG/ROADMAP "shipped" claims.

### Promised but missing

| ID | Sev | Supposed to exist | Reality |
|---|---|---|---|
| GAP-1 | **High** | **Body-weight logging.** Analytics draws a body-weight chart, the `LogBodyWeight` intent exists, the trainer platform treats weigh-ins as core data, and `SDBodyWeightEntry` exists. | **No screen can create a body-weight entry** (no UI calls an insert). The chart and the trainer weigh-in view can only ever be empty for real users. |
| GAP-2 | High | **Editable nutrition goals** (spec: each of kcal 800–20,000 and macros 10–600 g). | Goals are only derived at setup. There's no UI to override them. `Preferences.calorieGoal`/`…Goal` are written at setup and read nowhere (Dashboard reads `profile.*Target`), so they're dead duplicates (ARC-5). |
| GAP-3 | Med | **Theme** (spec: Light/Dark/Gold with live switching; the `gold`/`luxuryGold` keys exist). | No `preferredColorScheme` anywhere. Appearance offers only an accent colour, which is itself unused (UI-5). |
| GAP-4 | Med | **Calendar** (spec: Month/Week/Day views, Fri/Sat weekend highlight, today outline vs selected fill). | Month view only, no weekend highlight (the "Friday & Saturday" key exists but is unused). |
| GAP-5 | Med | **Workout display: count vs time** (`workoutMetricMode`, ISSUES #91 marked fixed). | Read by no UI. |
| GAP-6 | Med | **Timeframe mode** (spec: global Day/Week; Meals has a Day/Week toggle; `mealsTimeframeOverride`/`sleep…`/`workouts…` plus `effective…Timeframe`). | Only the Dashboard reads `global_timeframe_mode`. Meals, Sleep and Workouts have no week view, and all six override/effective properties are unread. |
| GAP-7 | Med | **Sleep goal** (`sleepGoalHours` pref). | It can't be set or displayed in the Sleep screen. Trainer charts hardcode 8.0 h. |
| GAP-8 | Med | **Rest-timer preferences** (`defaultRestTimeSeconds`, `restTimerSoundEnabled`, `restTimerVolume`, `vibrationEnabled`, and `rest_timer_beep.wav`). | All unread; the wav isn't even in the Xcode project (see WO-3). |
| GAP-9 | Med | **Sleep reminder time** (`sleepReminderHour`/`Minute`). | Unread. Sleep reminders only exist as calendar events. |
| GAP-10 | Med | **Workout history** (FR-1, and ROADMAP :853 claims PR/progression shipped). | There's no history browser, per-exercise progression or PRs, and `StrengthProgress` is unused. |
| GAP-11 | Low | **Primary dashboard metric** (spec: user-selectable). | Not implemented; no pref exists. |
| GAP-12 | Low | **Units.** FR-2 text says onboarding has a "units" step. | There's no units step and no imperial support, yet the catalog has `lbs` exercises (WO-11). Either drop `lbs` from the catalog or add a unit preference. |
| GAP-13 | Low | **Widgets / Live Activities / Siri intents / backup / notification actions** (STATUS "shipped"). | Not wired (WID-1/2, INT-1, UI-1, NTF-4); listed again here only for completeness. |

### Things that disagree with each other

| ID | Sev | Where | Misalignment |
|---|---|---|---|
| ALN-1 | High | Week start | The calendar grid uses `calendar.firstWeekday` (locale: Monday on en-GB and others), while WeekWidget, the schedule generator and "weekly" dashboard math assume Sunday. `SetupEngine.workoutScheduleDays` assumes Monday. The #17 convention (Sunday, Israel) isn't enforced in one place. |
| ALN-2 | High | Goals | Dashboard uses `profile.*Target`; Setup and Demo write `Preferences.*Goal`; the widget snapshot has its own `proteinGoal`; Analytics `GoalScoring` takes goals as parameters. There's no single goal source (ARC-5). |
| ALN-3 | Med | Language | Onboarding sets content language but not UI language; Settings sets UI language but not content (SET-4, SET-9). Notifications are English-only (NTF-9). Unit labels are English (UI-4). The user can end up with 3 languages at once. |
| ALN-4 | Med | "Done" state | Calendar event status, meal/session `sourceEventId`, the dashboard "planned vs done" counts, and the trainer adherence each compute completion differently (ARC-3). |
| ALN-5 | Med | Units display | Weight shows as `%.0f` in some places and `%.1f` in others (WO-12). Hebrew kcal/g appear in some places and English in others (UI-4, L10N-1). Calories are truncated in some places and rounded in others (UI-9). |
| ALN-6 | Med | Diet vocabulary | The UI emits vegetarian/vegan/pescatarian/keto/paleo; the domain knows only "herbivore" (DOM-1). The same applies to activity keys (DOM-5) and unit keys (WO-8). |
| ALN-7 | Low | Tabs | `AppTab` declares 5 tabs including `.calendar`; AppShell ships 4, and the test asserts 5 (TST-4). The `.calendarSchedule` route maps to the plain calendar. |
| ALN-8 | Low | Docs vs code | Listed in section 13 (DOC-1…DOC-8). |

### Decisions taken for the 5.5 fix branch (reversible)

- **PROD-1 (minors):** keep age 13+, but under-18s get no calorie deficit. Fat loss is presented as maintenance plus activity, with an explanatory note.
- **PROD-2:** fat loss isn't selectable when BMI < 18.5. Add a one-line caution in onboarding pointing people to a professional for eating concerns.
- **PROD-4:** add "Other / prefer not to say". BMR uses the midpoint constant (−78).
- **GAP-11 (primary metric), GAP-12 (imperial units):** deferred and listed, not built.
- **GAP-6:** implement the single global Day/Week mode across Dashboard, Meals, Sleep and Workouts, and delete the unread per-section override prefs.
