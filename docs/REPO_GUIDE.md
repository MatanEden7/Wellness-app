# Wellness App — Repository Guide

> Native SwiftUI / SwiftData iOS app (iPhone). No third-party dependencies.

---

## Architecture Overview

A **100% Swift** wellness tracker: meals, workouts, sleep, body weight, calendar
scheduling, analytics, widgets and Live Activities. Branch `6` is solo-only: the
trainer/trainee coaching layer lives on `5.5` / `trainer-platform`. The Flutter app this replaced lives on the `flutter`
branch. Superseded Flutter-era docs are in `docs/archive/`.

Eight modules in one local SPM package, `Packages/WellnessKit/Package.swift`. Dependencies
point downward only:

| Layer | Module | What |
|---|---|---|
| Models | `WellnessModels` | Value types and enums: `LocalDate`, `EventOccurrence`, vocabulary enums (`MuscleGroup`, `ExerciseUnit`, `ActivityLevel`, `DietType`, each with `init(legacy:)`), `ActivityAttributes` (imports ActivityKit) |
| Domain | `WellnessDomain` | Pure logic: `SetupEngine` targets and safety gates, workout/meal/calendar generators, `ProfileFit`, `MealPortionSolver`, `FoodNutritionMath`, `RestTimer`, `WorkoutHistory`, analytics helpers |
| Catalog | `WellnessCatalog` | Starter foods (235) and exercises (129) as JSON resources, bilingual authoring data |
| Persistence | `WellnessPersistence` | SwiftData `@Model`s, `SwiftDataStore` (`@ModelActor`), store protocols, in-memory doubles, `WellnessSchemaV1` + `WellnessMigrationPlan` |
| Services | `WellnessServices` | `NotificationCoordinator`/`NotificationScheduler`, backup, preferences, setup flags, content language and regeneration, widget snapshot, App Intents, `Log` |
| Stores | `WellnessStores` | `@MainActor @Observable` feature stores (meals, workouts, sleep, body weight, calendar, analytics, profile) |
| Sync | `WellnessSync` | Sync envelope, merge resolver, dependency order, outbox, cursor, server-stamped clock (transport not built yet) |
| UI | `WellnessUI` | SwiftUI screens, app shell and router, String Catalog (en + he) |
| Home widgets | `WellnessWidgetsUI` | SwiftUI views of the Custom Home widgets from plain readings, own String Catalog; shared by Home and the WidgetKit extension |
| Watch views | `WellnessWatchUI` | The Watch app's pages and complications from `WatchGlance` (WellnessModels only), so the package tests can draw them; strings stay in the Watch targets' catalogs (`\.watchStrings`); linked by the Watch app and its widget extension |
| Extension views | `WellnessExtensionUI` | The WidgetKit extension's own layouts (favourite meals, StandBy "Today" and readings, fasting and workout Live Activities, `StaleHint`) from plain values, so the package tests can draw them; strings stay in `Widgets/Localizable.xcstrings` (`\.extensionStrings`); linked only by the extension |

### Targets

| Target | Bundle ID | What |
|---|---|---|
| WellnessApp | `com.matan.wellnessx123` | Main app (`App/`, `WellnessApp.xcodeproj`) |
| WellnessWidgetsExtension | `com.matan.wellnessx123.widgets` | WidgetKit extension + Live Activities (`Widgets/`) |
| WellnessAppUITests | — | XCUITest E2E suite (`UITests/`) |

Both app and widget carry the App Group `group.com.matan.wellnessx123`.

---

## Storage

**SwiftData**, one `@ModelActor` (`SwiftDataStore`) behind every store protocol, and one
container from `WellnessContainer.create()` in `App/WellnessApp.swift`. A failure to open
the store shows a recovery screen instead of crashing.

- **Schema:** `WellnessContainer.modelTypes` is the single model list; the current
  version (`WellnessSchemaV5`, 5.0.0) reads it. 1.0.0–4.0.0 are frozen copies
  (`SchemaV1Models.swift` … `SchemaV4Models.swift`) and `WellnessMigrationPlan` holds a
  lightweight stage for each step (V3→V4 added the `SDWaterDay` table, one row per day,
  keyed `water:yyyy-MM-dd`; V4→V5 added `SDFastingSession` and `SDBodyMeasurement`,
  both Pro F5). New attributes must be optional or have a literal default.
- **Pro F5 (hidden):** `FastingFeatureStore` (`WellnessStores/FastingStore.swift`, one
  running fast, `FastingEndNotifier` → `NotificationScheduler.scheduleFastingEnd`, slot
  `fasting_end`) and `MeasurementFeatureStore` (`MeasurementStore.swift`) over
  `ProgressPhotoStore` (`WellnessServices`): photo files in Application Support /
  `ProgressPhotos`, excluded from backup, only ids in the database, never in the backup
  file (format 1.10.0). UI in `Screens/Fasting/` and `Screens/Measurements/`; both injected
  as environment stores by the app (`AppStores.fasting` / `.measurements`).
- **Custom Home layout (F6, hidden):** JSON text in `Preferences.homeLayout`
  (`home_layout`, in the backup allowlist; backup format 1.12.0). See "Custom Home
  architecture" below.
- **Sync metadata and tombstones:** every row is `SyncTracked`. Deletes are soft
  (`syncDeletedAt`). The tombstone filter sits *inside* fetch predicates, before
  `fetchLimit`. `purgeTombstones` runs from the Backup screen.
- **Updates are content-only:** `update*` never overwrites `createdAt`, `origin`,
  `sourceEventId`, `isFavorite` or `customRest`. Favorites change only through
  `set*TemplateFavorite`.
- **Indexes** sit on FK and date columns (`mealId`, `templateId`, `sessionId`, meal `date`
  and `loggedAt`, sleep `startedAt`). Joins are batched, not N+1.

### Data models

| Model | Content |
|---|---|
| `SDFoodItem` | Food catalog, nutrition per unit, allergen tags |
| `SDMeal` / `SDMealItem` | Logged meals (`date`, `loggedAt`, optional `sourceEventId`) |
| `SDMealTemplate` / `SDMealTemplateItem` | Reusable meals (generated or user); also recipe ingredient rows (`origin == recipe`) |
| `SDExercise` | Exercise library |
| `SDWorkoutTemplate` / `SDTemplateExercise` | Workout routines, rest rows |
| `SDWorkoutSession` / `SDSetEntry` | Sessions and logged sets |
| `SDSleepEntry` | Sleep |
| `SDBodyWeightEntry` | Weigh-ins |
| `SDScheduledEvent` | Calendar events and recurrence rules (the series) |
| `SDEventOccurrence` | Per-day state of a recurring event: completed, skipped, linked log |
| `SDUserProfile` | Physical stats, goals, derived targets |

### Calendar model

A `ScheduledEvent` is a *series*. `RecurrenceMatcher` decides which `LocalDate`s it lands
on, using one Gregorian calendar with Sunday = 1 (`Calendar.wellnessGregorian`).
Completing or skipping one day writes an `EventOccurrence` keyed by (eventId,
LocalDate). A day counts as "done" when a log (meal, session, sleep) is linked to that
occurrence. The series row is never mutated for a single day.

---

## Notifications

`NotificationCoordinator` is the only scheduler. It expands occurrences over 60 days
within iOS's 64-request cap and reschedules wholesale on launch, on foreground, after
calendar mutations, on preference changes, and from a `BGAppRefreshTask`.

| Identifier | Used for |
|---|---|
| `occ_<eventId>_<yyyy-mm-dd>` | event occurrences (the only ones a reschedule cancels) |
| `snooze_<eventId>_…` | real delayed snoozes |
| `rest_end` | the workout rest-over alert |

Notification actions arrive in `App/AppDelegate` and are handled by
`NotificationActionHandler` (`App/AppRouter.swift`). They are queued until the stores
have loaded.

---

## Setup & safety

`SetupCoordinator` seeds the catalog and generates templates and a schedule. It writes
`SetupFlags.setup_version` only after that succeeds; the shell stays covered until then,
and a killed setup resumes on next launch. "Delete Everything" resets the flag.

`SetupEngine` targets have these safety gates:
- no calorie deficit under 18 or at BMI < 18.5;
- "other" sex uses the midpoint constant;
- macro floors are scaled so the macros never sum above the calorie target.

User goal overrides live in `Preferences.*Override`, and the effective targets are the
profile targets unless overridden.

---

## What to show (L14)

Settings → "מה להציג" hides whole areas: Meals, Workouts, Sleep, Body weight, Schedule,
Home insights (plus the water and vitamins switches, moved into the same section).
- **Model**: `AreaChoices` / `AppArea` (`WellnessServices/AreaChoices.swift`) — pure, unit
  tested. Answers every "is this shown?" question: tabs (`shownTabs`), reminders
  (`remindsFor`, `remindsSleepDaily`), insights (`allows`, filtered *before* ranking in
  `RecentInsights.compute`), weekly summary (`limit`), widget snapshot (`apply`), Live
  Activities, monthly-report highlights, the first plan (`plan`). At least one of
  Meals/Workouts/Sleep always stays shown (`canHide`, repaired in `init`).
- **Storage**: one `UserDefaults` bool per area (`area_<name>_shown`, missing = shown), in
  the backup allowlist. No SwiftData change. `ReleaseScope.showsAreaChoices` off = all
  shown (`AreaChoices.effective`).
- **UI**: `AppContentView` reads `@StoredAreaChoices` and injects `\.areaChoices`; views
  read the environment (tests inject it). `AppRouter.areas` sends any tab / link /
  notification into a hidden area to Home.
- **Quiet**: on change, the app reschedules through `NotificationCoordinator` (which reads
  the areas on every `rescheduleAll`; `CalendarFeatureStore`'s change check includes them),
  rebuilds the weekly summary and widget snapshot, and reconciles Live Activities. Hidden
  data is kept; turning an area on rebuilds its reminders.
- **Onboarding** (option 2): the goal step asks "What do you want to track?"; without
  Workouts the training questions, equipment and injuries steps are skipped, without
  Meals the diet step; setup's first schedule drops events of untracked areas
  (templates are still built).

## Vitamins & minerals

Optional (`Preferences.micronutrientsEnabled`).
- **Data:** `WellnessCatalog/Resources/food_micronutrients.json`, generated by
  `tools/nutrition-data/build.py`. 211 of 235 foods use **USDA FoodData Central (SR
  Legacy)** lab data, each with its FDC id; 24 foods USDA doesn't list are marked
  estimates. See `tools/nutrition-data/README.md` for sources, rules and known limits.
- **Per-item maths:** logged items carry their kcal, so amounts are computed as *amount
  per kcal × item kcal*. That works for every serving unit without unit conversion.
- **Goals:** `MicronutrientTargets` (WellnessDomain) maps the profile's age and sex to
  the Dietary Reference Intakes (goals and upper limits), pinned to the published table
  by `MicronutrientReferenceTableTests`.
- **Report:** `MicronutrientIntake` builds it (low under 80% of goal, over above the upper
  limit, sodium as a ceiling) and ranks food sources per calorie.
- **Custom foods:** they have no data; the report exposes `coverage` so the UI can say so.

## Insights, adaptive target, last time

- **Insights:** `RecentInsights` (WellnessDomain) builds an `AnalyticsSnapshot` from stored
  records and runs `generateInsights` over the last 28 days; `AnalyticsFeatureStore.loadInsights`
  publishes the top three, shown on the Dashboard and Analytics (`InsightsSection`).
- **Adaptive calorie target:** `AdaptiveExpenditure` estimates real expenditure from 28 days
  of intake (≥ 14 complete days, today excluded) against the weigh-in slope (≥ 4 weigh-ins
  over ≥ 14 days, 7,700 kcal/kg), then applies the goal through `SetupEngine`'s safety
  gates. The Dashboard's `TargetSuggestionCard` offers it when the gap is ≥ max(100 kcal, 5%);
  Apply writes `Preferences.calorieOverride`, Later snoozes 7 days.
- **Last time / next weight:** `LastPerformance` finds the latest finished session with an
  exercise; the session screen shows the matching set and seeds the first set with
  double progression (+2.5 kg when every set hit the template's reps at one weight).
- **Smart progression (W-7, Pro, off — `ReleaseScope.proSmartProgression`):**
  `SmartProgression` (WellnessDomain, pure) updates a template's weight / reps after each
  finished session (upper +2.5 / lower +5 kg, light lifts by reps, bodyweight / band by
  reps then a harder variation, misses hold then −7.5%), plans deload weeks (5th week, or
  most lifts stalled twice: ~60% of the sets) and keeps hand edits. State and history live
  in UserDefaults (`SmartProgressionStore`, WellnessServices); `WorkoutFeatureStore
  .applySmartProgression` / `.smartDeload` (WellnessStores) wire it; the session shows
  `DeloadBanner` / `PlanAdjustedCard`, the template editor links `PlanChangeHistoryScreen`.
- **Recent foods:** `RecentFoods` ranks the last 30 days' foods for the food picker, each
  with its last amount. `MealFeatureStore.copyForToday` powers "Log again today".

## Nutrition math

`FoodNutritionMath` + `FoodServingKind` (WellnessDomain) is the single source of truth for
unit conversion, macro computation, and localized unit labels. Screens don't do unit
math.

### Recipes (L11)

A `Recipe` (WellnessModels) is ingredients (`foodId` + amount), servings and an optional
cooked weight — one shape for the user's recipes and future catalog recipes (Tzameret).
Stored without a schema change (`RecipeCodec`, WellnessDomain):

- its **food** (same id, `recipe-…`) is the nutrition snapshot that food search logs: per
  serving (`serving` unit), or per 100 g when the cooked weight is known (logged in grams,
  with a "one serving" shortcut). `FoodNutritionMath.recipeFood` builds it; ingredient
  tags carry over.
- a **meal-template row** with `origin == .recipe` (same id) holds the ingredients; item ids
  are `<id>#c000…` (rows have no order column), plus yield rows under the sentinel food ids
  `recipe-yield:servings` / `recipe-yield:cookedGrams`.

`MealFeatureStore` keeps these rows out of `mealTemplates` (`recipes` instead); editing a
recipe rewrites its food, so logged meal items (own kcal/macros) never change.

---

## Content language

English + Hebrew (Hebrew is the default). **Content is written in one language, once**,
at seed or generation time. Chrome (UI strings) follows the current language. Changing
content language is an explicit regeneration that keeps user renames and favorites.
Never key a lookup on a stored name: use catalog ids or the vocabulary enums.

## Theming

`WellnessModels/ThemeModels.swift` defines ten `ThemeToken`s (accent, background, surface,
nutrition/workout/sleep/weight, protein/carbs/fat) and a light + dark `ThemePalette`.
`ThemePresets.swift` holds the built-in palettes. `WellnessUI/Theme/WellnessTheme.swift`
resolves them into dynamic `Color`s and puts the result in the environment
(`\.wellnessTheme`) from `AppearanceModifier`.
- Screens read colours from the environment theme, never hardcoded `.orange`/`.blue`.
- `.themedScreen()` paints the background on tab roots and pushed routes.
- A missing token falls back to the original colour, which is how Classic stays identical.
- Semantic colours stay fixed on purpose: green = done, red = error, yellow = favourite.

## Localization

One String Catalog, `WellnessUI/Resources/Localizable.xcstrings` (1,320 keys, en + he, with
Hebrew one/two/other plural variations for counts). The widget extension has its own
small catalog (`Widgets/Localizable.xcstrings`). `App/Resources/Localizable.xcstrings`
holds only the store-recovery screen, which runs before the package UI can load. Use `Text("key", bundle: .module)` / `String(localized:bundle:)`.
`Tests/WellnessUITests` asserts en/he parity, format-specifier agreement, that referenced
keys exist, and that there is no hardcoded English in screens. It also hosts every
screen off-screen in both languages (`Render/`).

---

## Custom Home architecture (F6, §25)

Both flags `false` (`ReleaseScope.showsHomeEditor`, `proCustomHome`); off, Home is the
original card list, pixel for pixel (`HomeOriginalMatchTests`).

- **Layout model** — `WellnessServices/HomeLayout.swift`, pure and unit-tested.
  `HomeLayout` → `HomePage` (optional name, max 3) → `HomeRow` (1–3 cards sharing the
  width) → `HomeCard` (`HomeCardKind` stable string id — never rename one — `big`,
  `HomeWidgetOptions`). Kinds are single widgets (one metric) or cards (`isCombined`: the
  original Home cards, always alone in their row). `standard` == `classic` == the
  original Home; "איפוס" writes it, and storing it stores nothing.
- **What shows** — `resolved(HomeContext)`: hides kinds whose "What to show" area, water
  / fasting switch or Pro is off (kept, not deleted), skips unknown ids, caps a row at
  three, keeps a big widget alone; pages 2–3 only with Pro. `hidesEverything(onPage:)`
  tells "all hidden" from "empty". `ResolvedHomePage.rows(hiding:maxPerRow:)` drops empty
  Health / insight widgets and goes one per row at accessibility sizes.
- **Packer** — the editing operations return a new layout: `placing(_:on:)` (onto a
  card joins its row if there's room, else a new row below; a big target turns
  regular), `adding`, `removing`, `settingBig`, `settingOptions`, `moving(by:)` (VoiceOver),
  `joiningRowAbove`, `inOwnRow`, `moving(_:toPage:)`, `addingPage` / `renamingPage` /
  `removingPage`. A sanitize pass keeps any
  decoded layout valid (each kind once, no empty rows, big alone, ≤ 3 pages).
- **Migration chain** — `init(from:)`, format 4 written. Format 1 (cards with
  `HomeCardSize`) → rows via `migrated(v1:)`; format 2's split nutrition rows fold back
  into the card (`foldingNutrition`); formats 2–3 that are an untouched earlier default
  (`earlierDefaults`) read as the original Home (only below 4, so a chosen layout that
  happens to match is kept). A newer format decodes best-effort (unknown ids kept,
  hidden). `HomeLayoutCache` decodes the stored text once per change.
- **Readings** — `WellnessServices/HomeWidgets.swift`: `HomeWidgetReading.make(kind,
  HomeWidgetInputs, options)` is the only place a widget's numbers are decided (value,
  goal, progress, trend, change, caption, or why it's empty); `HomeNutritionReading` for
  calories & macros; `HomeWidgetSeries` for trend lines; `HomeCardKind.spokenValue` is
  the VoiceOver phrase shared with the iOS widgets.
- **`WellnessWidgetsUI`** — draws readings, never stores: `HomeWidgetView` (⅓ / ½ / full /
  big, fixed slot height, `ViewThatFits` fallbacks, accessory in the corner or below),
  `HomeNutritionWidgetView`, `HomeWidgetAccessoryView` (Lock Screen), `HomeWidgetCopy`
  (own catalog), `HomeWidgetPalette` (`\.homeWidgetPalette`: background, accents, the
  theme surface), `HomeWidgetSpeech` (VoiceOver), `HomeWidgetTextColor` /
  `ThemeSurfaceText` (4.5:1 text on the system fill or any theme surface).
- **App side** — `DashboardScreen` builds `HomeWidgetInputs` from the stores, lays out
  pages and rows, and draws cards straight into the page outside edit mode;
  `HomeEditor.swift` = edit tile (jiggle, "−", long-press menu, drag via
  `HomeDragItem`), drop delegates that re-pack live, gallery, widget settings sheet,
  page dots.
- **Extension reuse** — the WidgetKit extension links `WellnessWidgetsUI` and builds the
  same `HomeWidgetInputs(snapshot:)` from the app's snapshot, so a Home Screen widget is
  the in-app widget (`\.homeWidgetIsWidgetKitHost` = live timer, accentable parts, no
  slot height). `HomeScreenWidgetKind` (`HomeScreenWidgets.swift`) maps kinds to
  WidgetKit kinds and families.
- **Extension-owned layouts** — `WellnessExtensionUI` holds the extension's own views as
  plain-value layouts; `Widgets/*.swift` keep the WidgetKit side (configurations,
  timelines, App Intent buttons passed in, `ActivityViewContext` mapped to
  `WorkoutActivityValues`). `ExtensionViewAuditTests` draws them in Hebrew at default and
  xxxLarge on SE and 16 with the extension's real Hebrew strings: no overflow, no "…" on
  fixed text, long names cut only after shrinking. The sleep Live Activity and every
  Dynamic Island region (expanded, compact) are there too, at estimated region sizes.
  Controls and the island's minimal symbol stay in `Widgets/` (system-drawn, not audited).
- **Tests** — `HomeLayoutTests` (model, packer, migration, backup),
  `HomeWidgetFitTests` (every kind × state × width), `HomeOriginalMatchTests`,
  `HomePerformanceTests` (no redraw on scroll), `HomeWidgetSpeechTests`,
  `HomeWidgetContrastTests`, `ThemeSurfaceTextTests`.

## Widgets, Live Activities, Intents

- **Widgets** (`Widgets/`): Today, Next Up, Week, Streak and the lock-screen family. They read
  a `WidgetSnapshot` that the app writes to the App Group (`WidgetSnapshotWriter`) on
  launch, on foreground and after data changes, then reloads the timelines. Each widget
  checks the snapshot is from today and deep-links through the app's URL scheme.
- **Reload budget** (`WellnessServices/WidgetReloadPlan.swift`): the writer reloads only the
  kinds whose snapshot part changed (`WidgetReloadPlan.kinds(old:new:)`), taps go through
  `WidgetReloader.reload(after:)`, and every timeline asks again via
  `WidgetTimelinePolicy.refreshDate` (after its last clock moment, ≤ 6 h). A new snapshot
  field must be added to `WidgetReloadPlan.fields`, a new widget kind to `.parts` (tests fail
  otherwise).
- **Freshness** (widgets and Watch): the writer watches the stores, so a write in the app
  saves the snapshot once, reloads its kinds and (through the app's `save`) pushes the
  Watch glance. Writes the stores can't see go through `OutsideWriteSignal`
  (WellnessServices) → `OutsideWriteRefresh` (WellnessStores):
  - widget / control / Live Activity taps (`WidgetReloader.reload(after:)` posts a Darwin
    notification) and Watch taps → the inbox writes them;
  - a Siri weigh-in → the body-weight store reloads;
  - foreground and the background refresh → `refreshAll()` (Apple Health, weigh-ins,
    taps).

  `DataFreshnessTests` covers every path.
- **Custom Home on the widgets** (§25, both flags `false`): pure logic in
  `WellnessServices/WidgetCustomHome.swift`, WidgetKit glue in `Widgets/WidgetButtons.swift`
  and `Widgets/CustomHomeWidgets.swift`.
  - *Buttons* (H6, free, `showsHomeEditor`): "+1 glass" / "Weigh in" on Today, "Mark done"
    on Next Up. The extension can't reach SwiftData, so a tap is queued in the App Group
    (`WidgetActionQueue`); `WidgetSnapshotStore.loadResolved` lays pending taps on the
    snapshot so the widget updates at once, and the app's `WidgetActionInbox` writes them
    into the water / calendar stores at launch and on every activation (then removes them).
    "Weigh in" is a link to `wellness://weight/new` (Analytics opens its weigh-in sheet).
  - *Widgets you configure* (H5, Pro, `proCustomHome`): "Today, your way"
    (`TodayCustomWidget`, App Intent: calories / macros / water) and "My stats"
    (`MyStatsWidget`, up to 4 of `WidgetStat`, small/medium/large). The free Today widget
    stays a `StaticConfiguration` so nobody gets an "Edit widget" menu that does nothing.
    **Hiding a kind**: `WidgetBundleBuilder` has no `if`, so both are always in the bundle and
    return no `supportedFamilies` while `WidgetFeatureGate.customHome` is false — a widget
    with no families never shows in the gallery. Pro is read from `WidgetProState`, the
    resolved `ProFeatures` the app shares in the App Group (same rule as
    `ProFeatures.resolved`; feature id `"customHome"`).
  - *Home widgets on the Home Screen* (§25, `showsHomeEditor`): one WidgetKit kind per
    single-metric Home widget (`HomeScreenWidgetKind`, 19 kinds, raw value = the
    `HomeCardKind` id, kind string `Home.<id>` — never rename), small / medium / large drawn
    with the in-app `HomeWidgetView` (WellnessWidgetsUI, linked into the extension) at ½,
    full and big; calories, protein, water, steps, fasting, next workout and streak also on
    the Lock Screen (circular / rectangular / inline). Pure part in
    `WellnessServices/HomeScreenWidgets.swift`: `HomeScreenWidgetGate.families` (what the
    gallery offers) and `HomeScreenWidgetKind.content` — the in-app reading
    (`HomeWidgetReading.make` over `HomeWidgetInputs(snapshot:)`) or a placed-widget state
    (hidden, locked, no snapshot, quick log). Views in `Widgets/HomeScreenWidgets.swift`
    (`HomeKindWidget<Tag>`, a tag type per kind because a `Widget` needs `init()`). The
    snapshot carries Health (steps, active energy, heart rate), last night, sleep goal,
    weight + 30-day trend, next / today's workouts, today's plan, fasting and the top insight
    (worded by the app through `widgetTopInsight`); the writer watches Health, body weight
    and fasting too. Kinds with settings use `HomeKindSettingsWidget` (App Intent edit menu:
    `HomeGoalWidgetSettings` / `HomeTrendWidgetSettings`, applied through
    `effectiveOptions` only with Pro Custom Home). Lock Screen = `HomeWidgetAccessoryView`;
    the system sizes draw `HomeWidgetView` in WidgetKit host mode (`homeWidgetIsWidgetKitHost`: system margins, live fast, accent marks); `LiveFastView` is parked. Timelines read the
    snapshot once (`WidgetSnapshotStore.loadResolved(at: [Date])`) and hold a handful of
    entries.
  - *Fasting Live Activity*: `FastingActivityAttributes` (WellnessModels),
    `LiveActivityController.syncFast`, driven by `LiveActivityCoordinator` (fasting store
    + pending taps via `LiveActivityPlanner.fastingSummary`). Fast taps use the Live
    Activity intents in `WellnessServices/AppIntents/FastingActivityIntents.swift`
    (run in the app's process); view in `Widgets/FastingLiveActivity.swift`.
  - *Watch*: `WellnessWatch/` (app: receives `WatchGlance`, saves to its App Group) and
    `WellnessWatchWidgets/` (complications). They link only `WellnessModels` (the package
    now lists watchOS). iPhone side: `App/WatchGlanceSender.swift`, fed from the widget
    writer's `save`; mapping `WatchGlance(snapshot:now:)` in WellnessServices.
    Watch taps: `WatchAction` / `WatchActionQueue` (WellnessModels, the Watch's queue and
    optimistic `applying`), sent by `WatchLink` (Watch app) on the glance's session;
    on the iPhone `WatchGlanceSender` receives them → `WatchActionReceiver.enqueue` (widget
    tap queue, same id) → `WidgetActionInbox.drain`; `WidgetActionLedger` (written ids,
    fed by `WidgetActionQueue.remove`) refuses replays and rides in the glance (`applied`).
  - *Favourite meals*: `Widgets/FavoriteMealsWidget.swift` (widget, `LogFavoriteMealIntent`,
    `FavoriteMealEntity`, control). Snapshot `favoriteMeals` from
    `WidgetSnapshotBuilder.favoriteMeals`; taps = `WidgetAction.logMeal` (optimistic totals in
    `WidgetActionQueue.apply`); logged by `WidgetActionInbox` via `mealFromTemplate`.
  - *Gallery*: `WidgetGallery` (WellnessServices) — every widget kind and its sizes at the
    build's flags; every widget's `supportedFamilies` reads it (`galleryFamilies`), a test
    pins the flags-off set (pre-F6) and scans `Widgets/` for widgets that skip it.
  - *StandBy*: `Widgets/StandByWidgets.swift` — `StandByReadingView` (small Home widgets
    without their background) and the "Today at a glance" widget (`StandBySummary`).
  - *Template links*: `MealTemplateLinks` (WellnessServices, App Group) — meal id →
    template id, written by `MealFeatureStore.mealFromTemplate` and the inbox.
  - *Controls*: `Widgets/WidgetControls.swift` (water, meal, fast) and the favourite-meal
    control, compiled in by `WELLNESS_WIDGET_CONTROLS = YES` (one setting), mirrored in
    `WidgetControlsGate` / `ReleaseScope.showsWidgetControls`. Smart Stack rules:
    `HomeScreenWidgetKind.relevance` / `relevanceDates`.
  - *Tap queue*: one App Group defaults key per tap (`widget_action.<id>`), so the
    extension appending and the app removing never rewrite each other's list. Start / stop fast is a queued
    widget tap like water (`.startFast` / `.stopFast`, written by `WidgetActionInbox`
    through `FastingFeatureStore`). The old Lock Screen calorie and streak widgets leave the
    gallery once these show (placed ones keep working).
- **Live Activities**: Workout (exercise, sets, rest end) and Sleep (elapsed). Started,
  updated and ended by `LiveActivityController` from the session and sleep lifecycle;
  stale ones are ended at launch.
- **App Intents** (`WellnessServices/AppIntents`): Log Body Weight writes an entry. Log
  Meal, Start Workout and Start Sleep open the app on the right screen through a pending
  deep link. The `AppShortcutsProvider` (Siri phrases, en + he) has to live in the app
  target (`App/AppShortcuts.swift`): the system ignores a provider declared in a package.
- **Deep links**: `wellness://tab/<tab>`, `wellness://meals/new`, `wellness://calendar`,
  `wellness://weight/new` (weigh-in),
  parsed by `WellnessDeepLink` and routed by `AppRouter.open(url:)`.
- **Background refresh**: `App/BackgroundRefresh.swift` (`com.matan.wellnessx123.refresh`)
  tops up notifications and widgets roughly every 12 hours.

---

## Key files

| Path | Purpose |
|---|---|
| `App/WellnessApp.swift` | `@main`, container (with recovery screen), `AppStores`, scene-phase hooks |
| `App/RootView.swift` | Start path → onboarding → shell |
| `App/SetupCoordinator.swift` | First-run seeding and generation |
| `App/StoreRecoveryView.swift` | Shown if the SwiftData store can't be opened |
| `App/AppShortcuts.swift` | Siri / Shortcuts phrases |
| `App/AppDelegate.swift`, `App/AppRouter.swift` | Notification delegate and action handler |
| `Packages/WellnessKit/Sources/WellnessUI/AppRoute.swift` | Tabs, routes, `AppRouter`, deep links |
| `Widgets/` | WidgetKit extension |
| `Packages/WellnessKit/Tests/WellnessGoldenTests/Corpus/` | Golden corpus, replayed by `WellnessGoldenTests` |
| `Packages/WellnessKit/Tests/WellnessTestSupport/` | Shared test library: fixed clock, fixtures, store harness, fakes for system edges |
| `tools/test.sh`, `tools/coverage/` | Test entry point and the per-module coverage gate |
| `.github/workflows/swift.yml` | CI |
| `docs/` | Project tracking (see `CLAUDE.md`); `docs/DEBUG.md` is the audit |

---

## Development

See `docs/TESTING.md` for suites and CI, and `docs/RELEASE.md` for shipping.

```bash
tools/test.sh fast        # or: release | full | coverage | tz | e2e
xcodebuild -project WellnessApp.xcodeproj -scheme WellnessApp \
  -destination 'generic/platform=iOS Simulator' build
```

### Tech stack

- **Swift 6.2**, Swift 6 language mode, strict concurrency
- **SwiftUI**, **SwiftData**, **WidgetKit** + **ActivityKit**, **AppIntents**, **BackgroundTasks**
- iPhone only, portrait. **Deployment target iOS 18.0**, because the main test phone runs
  iOS 18.7. iOS 26 APIs (Liquid Glass) are used behind availability checks.
- Signing team `R6NSBVKVXV`. No third-party packages.

---

**Last updated**: 2026-12-01
