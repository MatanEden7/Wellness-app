# Changelog

Notable completed work, most recent first. Update when a feature or fix ships —
see `CLAUDE.md` for the full doc-tracking rules.


## 2026-12-16 — A new weigh-in shows on Home right away

- Adding a weight no longer waits for the Apple Health write before Home refreshes, so the
  number appears at once and the Add button is free for the next entry (BR-5). Health is
  written right after, in the background. `BodyWeightSaveFlowTests`.

## 2026-12-16 — Widgets and Watch stay fresh after every kind of write

- `DataFreshnessTests` follows each write path through to one snapshot save, one reload of
  exactly the widget kinds that show it, and the Watch glance from that save.
  - Covered: meals, water, workouts, fasts, weigh-ins, calendar events and marking them
    done, sleep, widget / control / Live Activity taps, Watch taps, a Siri weigh-in, Apple
    Health on refresh.
- Gaps fixed:
  - **A weigh-in from Siri / Shortcuts** went through its own store; the widgets and the
    Watch didn't show it until the app restarted. The intent now tells the running app,
    which reloads the weigh-ins (`OutsideWriteSignal` → `OutsideWriteRefresh`).
  - **Widget, control and Live Activity taps** were written only when the app next came to
    the front. A tap now tells the running app (a Darwin notification from the extension,
    a direct call from the fast's Live Activity intents), which writes it at once. The
    other widgets and the Watch follow.
  - **The background refresh** never read Apple Health. It now reads steps, energy and
    heart rate, reloads weigh-ins and writes waiting taps before rebuilding the widgets.
    Coming back to the app does the same.



## 2026-12-16 — New-event sheet: plain-Hebrew repeat, half-hour default, repeat end, soft "around then" note

- Date and time are two pickers on the app's Gregorian calendar in the app's language
  (week from Sunday, right to left in Hebrew).
- Default start: the next round half hour on the chosen day (14:10 → 14:30), never
  past 23:30 so it stays on that day. Was the next whole hour.
- Under the repeat, the plain sentence: "כל יום ראשון ושלישי", "כל חודש ב־10 בחודש",
  "כל יומיים", "פעם אחת", with ", עד 30 באפריל 2026" when it ends.
- New "מסתיים" toggle with a "חוזר עד" date (saved as the series' end). An end
  before the first day shows a red note and blocks the save; an empty name blocks it
  too, with a VoiceOver hint.
- Soft conflicts: plans within an hour on that day (not done, not skipped, not the one
  being edited) show as a grey "באותה שעה בערך: …" note. Never blocks.
- Reduce Motion: the repeat-end row appears without animation.
- `EventDraftRules` and `RecurrenceSentence` (pure) and
  `CalendarFeatureStore.nearbyEvents(at:within:excluding:)`.
- Tests: `EventDraftRulesTests` (fixed clock, he and en sentences, validation),
  `CalendarNearbyTests` (real store), `EventSheetRenderTests` (he/en, light/dark, new
  and editing); the CAL-5 default-start tests moved to the half-hour rule.
## 2026-12-16 — Watch app and complications pixel-tested

- New module `WellnessWatchUI`: the Watch app's pages (calories with favourites, water,
  fast, next workout) and its complications, moved out of the Watch targets. They take
  plain values; taps go out through a `send` closure.
  - The Watch stays hidden (`ReleaseScope.showsWatchApp` false).
- `WatchViewAuditTests` draws them with the Watch targets' real Hebrew strings:
  - Hebrew right to left, 41, 45 and 49 mm;
  - pages at the default size, xxxLarge and the largest size; complications up to
    xxxLarge;
  - ordinary and very long names, timers frozen;
  - no overflow, no fixed text cut with "…", long names cut only where a name is shown;
  - sizes are estimates;
  - circular and corner complications are not drawn (Mac or watchOS-only drawing).
- Fixed:
  - pages too tall at the largest text now scroll;
  - favourite meals put the calories under the name when both don't fit;
  - the stale line falls back to "Not up to date" (לא מעודכן) instead of breaking a word;
  - rectangular complications drop the bar, then the name, then a second line, as large
    text needs;
  - "Open on your iPhone" (פתחו באייפון) where the full sentence is cut;
  - inline complications show a short value ("1,240", "5/8", the workout's time)
    instead of a sentence the face would cut;
  - the fast timer picks a font that fits.



## 2026-12-16 — Calendar day view: status, skip and undo, move one day, one empty action

- The day's list (`CalendarDayList`) shows each event's status in words and marks,
  a "דולגו" section with "בטלו את הדילוג" for each skipped occurrence, and what was
  logged without a plan. An empty day says so and offers one action: "הוסיפו ליום הזה".
- Actions (context menu, swipe and VoiceOver's actions, one tested list): mark done /
  not done, skip this day, move to another day, edit, delete. A done day offers only
  undo, edit and delete. Day-view strings use plural address.
- Move to another day: a date picker; a one-off changes its date, a recurring event
  skips that day and gets a one-off copy at the same time on the new day. A toast
  "הועבר ל…" offers undo for 5 seconds, which puts it back exactly.
- Store (`CalendarFeatureStore`): `skippedEvents(on:)`, `skipOccurrence`,
  `restoreOccurrence`, `moveOccurrence`, `undoMove`; days before the loaded window
  load first (BR-4).
- VoiceOver reads a row as "רגליים, 18:30, פוספס"; Reduce Motion drops the toast's
  slide and the list's animation. "Missed" now uses the app's word (פוספס) in the
  legend and the spoken day too.
- Tests: `CalendarDayActionsTests` (real store, fixed clock: skip, restore, past skip,
  recurring and one-off moves and their undo, an old day outside the window),
  `CalendarDayViewTests` (actions, Hebrew speech, copy), `CalendarDayRenderTests`.
## 2026-12-16 — Dynamic Island and sleep Live Activity audited

- The Dynamic Island regions of the fast, workout and sleep Live Activities, and the sleep
  Live Activity itself (Lock Screen, Watch), move into `WellnessExtensionUI` and into
  `ExtensionViewAuditTests`.
  - Island region sizes are estimates for an iPhone 16 (expanded: sides 90 × 52, centre
    150 × 52, bottom 330 × 56; compact 56 × 36).
  - The probe is taken twice, because a ticking timer can change between its two drawings.
- Fixed:
  - compact timers ("15:00:00") step down to a fixed 10pt instead of being cut;
  - rest countdowns pick a font that fits;
  - the island's fast centre takes a smaller timer at large text;
  - "Set 2/4" falls back to "2/4";
  - the workout's exercise name in the island shrinks, then is cut, instead of
    pushing the countdown or badge out;
  - "Sleeping since" falls back to "Since";
  - on the watch, the rest and sleep layouts drop the line under the timer when large
    text leaves no room.

## 2026-12-16 — The extension's own widget views are pixel-tested

- New module `WellnessExtensionUI`: the extension's own layouts, moved out of `Widgets/`
  with no change to what they show. Covers favourite meals, StandBy "Today" and the
  StandBy reading, and the fasting and workout Live Activities (Lock Screen and Watch Smart
  Stack). They take plain values; the extension passes its App Intent buttons in.
- `ExtensionViewAuditTests` checks each view in Hebrew with the extension's real strings:
  - iPhone SE and 16, default size and xxxLarge, ordinary and very long names;
  - nothing draws outside its frame;
  - no fixed text is cut with "…";
  - long names are cut only after shrinking, and only where a name is shown.
- Fixed what it found:
  - favourite meals show as many rows as fit (3 overflowed on the SE);
  - running timers pick the largest font that fits: they were cut ("15:0…") because
    timer text doesn't shrink;
  - the stale line falls back to "Not up to date" (לא מעודכן);
  - the workout badge's idle state says "Not up to date";
  - the watch badge drops to its icon when the words don't fit;
  - "Goal reached" drops its tick before being cut;
  - the fast's Lock Screen line falls back to "Goal 04:00";
  - StandBy "Today" falls back to "/ 2,700";
  - a StandBy reading drops its unit when large text leaves no room.


## 2026-12-16 — Shared widget views: 29 of 37 "…" cuts fixed, insights cut by decision

- Empty messages, workout names and Lock Screen value rows never end in "…" now
  (`HomeWidgetTruncationTests`, Hebrew, iPhone SE and 16, default and xxxLarge). Each
  text tries itself whole at its natural height (a line limit made a cut text look like
  it fit), then smaller type, then a shorter form, and only then shrinks:
  - empty messages: dash + message, message alone, smaller type;
  - next workout: whole name, smaller type, its short name (`HomeWidgetCopy.shortTitle`:
    "רגליים, ישבן וגב תחתון — אימון כוח מלא" → "רגליים"); the time always shows;
  - Lock Screen value row: "of goal" goes first, then the unit (the bar keeps the goal);
    the title line shrinks instead of cutting.
- Insights: a sentence with no short form. Smallest type first, then "…" (the whole
  sentence is a tap away); the 8 cases left are the test's accepted list, and a check
  keeps that list to filled insights only.


## 2026-12-16 — Calendar month grid: status marks, legend, VoiceOver per day (Hebrew)

- Each day shows how it went, one mark per status, by shape as well as colour: done ●,
  missed ■, skipped — (skipped days showed nothing before), planned ○. A centered
  legend under the grid names them. The week strip uses the same cells.
- VoiceOver reads each day as a sentence: "יום שלישי, 15 בדצמבר, 2 אימונים, אחד
  הושלם": the date, today, what the day holds by kind, then done / missed / skipped,
  with Hebrew plural forms. Unplanned logs count as done.
- Week starts Sunday (unchanged, now tested); today and the selected day keep their
  ring and fill. The grids take "today" from the app's clock (`homeNow`), so tests
  draw a fixed day.
- Tests: Sunday-first grid, day counts from the real store, the exact Hebrew sentences,
  legend and speech copy in both languages, the grid drawn in Hebrew and English,
  light and dark, within its frame, and the whole month as VoiceOver hears it.
- BR-4 close-out: release suite and the flags-on Release build pass.

## 2026-12-16 — Truncation audit: no fixed "…" in the extension

- `HomeWidgetTruncationTests` finds text cut with "…" inside the shared widget views: it
  draws each form twice, with head and tail truncation, and diffs the two. Covers Hebrew
  RTL at the default size and xxxLarge, iPhone SE and 16, Home Screen and Lock Screen.
  37 found, all in `WellnessWidgetsUI`:
  - empty messages on small widgets at xxxLarge;
  - insight sentences;
  - next-workout titles;
  - the Lock Screen value row at xxxLarge.
  They are listed in the test's `known` baseline (new ones fail, fixed ones must be
  removed) and handed to custom-home in the shared notes.
- Extension-owned layouts: every line-limited Text in `Widgets/` now shrinks before it
  truncates (16 + 6 places: fixed labels to 70%, user text such as meal names, event titles
  and exercise names to 85%, then "…"). A source scan keeps it that way.

## 2026-12-16 — Home: cold start measured, first day says what to do next

- Cold start with the demo user's history (`HomeColdStartTests`): launch loads + Home's
  first frame take ~60 ms at 90 days on an M-series Mac (~1.5× an empty store); Home's
  own first frame is ~40 ms with no history, 90 days or a year. Nothing over budget, so
  nothing cut. Tests: 90 days within 3× an empty store (a ratio: load-immune), a year draws
  the first frame as fast as nothing. Home now has a clock (`homeNow`) so tests show the
  dataset's day. The one cost that grows is the calendar's load (ISSUES BR-4).
- First day: no more "0 of 2,100", "0 workouts" or "0 days in a row". Calories, macros,
  workouts and streak show a prompt instead ("רשמו ארוחה", "התחילו אימון", "התאמנו היום
  כדי להתחיל רצף"); every empty widget names one action (sleep, weight, schedule, water,
  Health, insights) and tapping it opens that action (`HomeWidgetReading.emptyLink`). A
  day not started yet in a week with meals still shows its true zero.
- Classic Home (what ships): the nutrition card gets a "רשמו ארוחה" button when nothing
  is eaten, an empty schedule says "אין משהו להיום. הוסיפו ללוח" and opens the
  calendar, and the workouts and sleep figures show a dash and their prompt and open
  their tab.

## 2026-12-16 — Empty Home Screen widgets open their next action

- A placed Home Screen widget with nothing to show opens its one next action
  (`HomeScreenWidgetKind.tapLink`, from `HomeWidgetReading.emptyLink`): calories / macros
  → new meal, workouts and streak → workouts, sleep → sleep, weight → weigh in, next
  workout / schedule → calendar. A full widget, and empties with no single action (water,
  fasting, Health, insights), still open the kind's screen.
- Tests: every kind × full / first day / blank, built from real snapshots; every link
  parses back; a source scan keeps the extension on `tapLink`.
- The overflow audit now asserts its first-day state holds the new first-day texts
  (nothing eaten, no workouts, no streak); they fit every size, Home Screen and Lock
  Screen, in Hebrew up to xxxLarge.

## 2026-12-16 — Live Activities: clean ends, stale states, Hebrew

- Start / update / end is one tested plan (`LiveActivityLifecycle.plan`): the activity for
  the running fast / session / night is updated in place, duplicates and leftovers end,
  and nothing outlives what it shows. An activity the system ended (its ~8-hour cap, a
  reboot) while the fast still runs is cleared and started again on the next app open,
  so a 16-hour fast no longer loses its Lock Screen clock at hour 8.
- Stale states: the fast goes stale at its goal and redraws as "Goal reached" (הגעת ליעד)
  while the clock keeps counting; a rest that runs out shows "Rest over" (המנוחה
  הסתיימה) instead of 0:00; a workout with no update for an hour (app killed, session
  forgotten) says "Open the app to update" instead of "Working".
- Hebrew RTL: timers and "סט 2/4" are digit runs joined by ':' / '/', which bidi keeps
  left to right; the compact timers now shrink instead of truncating.

## 2026-12-16 — Widget reload budget: reload only what changed

- The snapshot writer compares each new snapshot with the last one and reloads only the
  widget kinds that read a changed part (`WidgetReloadPlan`): logging food reloads the
  calorie widgets, not sleep, weight or water; an unchanged write reloads nothing; a
  burst of foods is one reload (debounce); a write that only moves the clock reloads the
  "stale" widgets at most once an hour. First write and a change of shown areas reload all.
- Widget, control and Live Activity taps reload only the kinds and controls they change
  (`WidgetReloader`); the Watch app reloads only the complications whose value changed.
- Timelines: no more 15-minute polling (~96 wake-ups a day per widget). Each timeline has
  entries at the moments the clock changes it (midnight, a fast's goal, each event start,
  the stale moment) and asks again after the last, at most every 6 hours
  (`WidgetTimelinePolicy`). Watch complications ask again after midnight instead of never.
- Tests count reloads per action (writer, taps, Watch) and a source scan keeps
  reload-all and fixed polling out of the widgets, Watch and intents.

## 2026-12-16 — Widgets never clip at large text (Hebrew, every size)

- Overflow audit (`HomeWidgetOverflowTests`): every Home widget's Home Screen form (small,
  medium, large, calories & macros) and Lock Screen form (circular, rectangular), filled,
  first day and empty, in Hebrew RTL, on an iPhone SE and an iPhone 16, from the default
  text size to AX5. Anything drawn outside the widget fails. macOS ignores Dynamic Type,
  so iOS sizes are simulated (same text, less room).
- Found: nothing clips up to xxxLarge; from AX1 the small and medium widgets clip on the
  SE (water and fasting sideways beside their corner button, calories & macros at the
  bottom), and from AX3 most widgets do.
- Fix: every widget in the extension caps Dynamic Type at xxxLarge (`WidgetTypeCap`), as
  WidgetKit can't grow a widget; a source scan keeps new widgets capped. In-app widgets
  still grow.

## 2026-12-16 — Pro subscription and HealthKit mapping under test

- `ProSubscription` 65% → 100%: entitlement states (none, active, trial, grace, expired,
  revoked, refunded), restore, the offline launch, the cached gift across relaunch, and
  `ProFeatures.resolved` across all 128 flag combinations × Pro × subscription switch.
- HealthKit: the pure mapping (workout kinds, asleep stages, sex, day bounds with DST,
  step rounding, permission types) moved out of `HealthKitSource` into
  `HealthKitMapping`, unchanged, now tested (96.8%). `HealthKitSource` keeps the device calls.
- Services coverage: 91.5% with every file, 96.0% leaving out the two device-only files.
- Watch complications rank themselves in the Smart Stack (`WatchGlance.relevance`): a fast
  in its last hour or past its goal (90/100) and a workout within two hours (80) rise above
  water (30) and calories (20); old day totals sink to 0, a fast stays up overnight. Hidden
  with the Watch app (`showsWatchApp`).

## 2026-12-14 — Every Home widget on the iPhone Home Screen and Lock Screen (hidden)

- **Home Screen** (§25, `showsHomeEditor` = off): every Home widget — 19 — in the iOS
  gallery, each with a Hebrew name and description: calories, protein, carbs, fat, water,
  today's plan, next workout, fasting timer, workouts, streak, sleep, last night, weight,
  weight trend, steps, active energy, heart rate, insights, quick log. Small, medium and
  large (= the in-app ½, full and big layouts), drawn with the in-app widget's own view
  (`WellnessWidgetsUI`) so both look the same. Hidden areas and Pro follow the app; a
  placed widget whose feature is off says so instead of going blank.
- **Lock Screen**: calories ring, protein, water, steps, fasting timer, next workout and
  streak as circular / rectangular / inline. The old calorie and streak Lock Screen
  widgets leave the gallery once these show.
- **Buttons**: +1 glass (water, quick log), start / stop fast (fasting timer, quick log),
  meal and weigh-in links (quick log). Taps show at once and reach the app's data when it
  next opens.
- Watch link hardening (hidden): taps wait for the session, are refused without the
  iPhone app, survive the iPhone dropping out mid-send; late older glances are ignored;
  the first glance after an iPhone restore always goes. Snapshot writer tests now cover
  its store watching and the App Group path (writer gains an injectable `defaults`).
- **Apple Watch app** (hidden, `showsWatchApp`): Digital Crown pages — calories ring with
  favourite meals, water, fast, next workout, "last updated" — and actions (+1 glass,
  start / stop fast, log a favourite meal) sent to the iPhone; instant on the Watch,
  written once on the iPhone even if delivered twice.
- Widgets ship-readiness: widgets keep working on a snapshot from an older app (fields
  read one by one; a missing time reads as stale), unreadable widget taps no longer sit in
  the App Group forever, Watch glances from another iPhone version still read, and no
  force unwraps in the timelines. One list (`WidgetGallery`) says which widgets a build
  offers; with default flags it's exactly the first-release set (tested).
- **StandBy**: small Home widgets show one big number on the nightstand (red at night);
  new "Today at a glance" widget (calories, water, fast, next workout).
- Widget controls switch on with one setting (`WELLNESS_WIDGET_CONTROLS`, FF
  `showsWidgetControls`); favourite meals count renamed meals by the template they came from.
- **Favourite meals** widget and control: log a favourite meal in one tap from the Home
  Screen or Control Center; calories update at once (hidden until the Home editor ships).
- Widgets say "פתחו את האפליקציה לעדכון" when the app hasn't refreshed them for 6 hours.
- Fix: the water Smart Stack window was an hour off on the two DST-change days.
- VoiceOver reads widgets, Live Activities and Watch complications as one phrase
  ("1,200 מתוך 2,670 קלוריות").
- Watch: refreshed on launch and background refresh; wakes an asleep Watch within its
  daily budget; Watch app icon; embedding behind `showsWatchApp`.
- **Apple Watch complications** (not shipped yet): calories, water, fast timer and next
  workout from the iPhone over WatchConnectivity; new Watch app and widget targets.
- **Fasting Live Activity** (Pro): live time fasted, ring to the goal, end time and
  Stop on the Lock Screen, Dynamic Island and Watch; follows the widget, control and app.
- **Calories & macros** Home Screen widget (medium, large), the combined nutrition card.
- **Controls** for Control Center, the Lock Screen and the Action button: +1 glass of
  water, log a meal, start/stop fast (hidden until the Home editor ships).
- **Smart Stack**: the fast timer, next workout and water widgets rise when they matter.
- Widget settings set without Pro now say "Settings need Pro".
- **Pro widget settings**: an iOS edit menu on widgets that have settings in the app —
  "show what's left", "hide the trend" — applied with Pro Custom Home.
- **Live fasting clock** on the Home and Lock Screen; Lock Screen widgets drawn with the
  shared Home views, values hidden on a locked phone when iOS is set to.
- Widget taps can no longer be lost when the app picks them up at the same moment (one
  stored entry per tap); widget timelines read the shared data once.
- The widget snapshot now carries Apple Health (steps, active energy, heart rate), last
  night's sleep, weight and its 30-day trend, next and today's workouts, today's plan, the
  fast and the top insight (worded by the app); it refreshes on Health, weight and fasting
  changes too.

## 2026-12-14 — Custom Home redesign: single widgets in rows (hidden)

- **Pro themes stay readable**: cards and Home widgets on a theme's own surface take
  their text colours from it — black or white by luminance, and a second level blended
  only as far as 4.5:1 allows (`ThemeReadability.text(onSurface:)`, set as the
  primary / secondary / tertiary styles). Tested on every preset and 500 colours.
  Classic unchanged. **Widget settings (Pro)**: live preview on top, a plain line under
  each switch, "חזרה לברירת המחדל". **Cleanup**: the macro-rings card's never-used
  small / large sizes and 23 strings left from format 1 removed (the migration readers
  stay); the Pro entry now says "עמודים נוספים והגדרות ווידג׳טים" (sizes are free).
  REPO_GUIDE: "Custom Home architecture".

- **Widgets read and look right for everyone**: VoiceOver reads each Home widget as its
  title, then value, goal and unit in one phrase — "1,200 מתוך 2,670 קלוריות" — the
  same phrase as the iOS Home Screen, Lock Screen and Watch widgets (`HomeWidgetSpeech`,
  a test per kind). Light mode: units, "מתוך X" and captions were ~3.2:1 (the system's
  60% grey over the widget's grey fill); they now use solid greys at 5.4:1+ light and
  4.8:1+ dark (tested on every page background; tinted widgets keep the system's).
  Edit mode: the "−" badge sits centered on the corner, at a fixed size, so it never
  covers a card's content at large text; the jiggle shrinks on tall cards; with Reduce
  Motion widgets no longer sit tilted.

- **Merge readiness (flags off = the working branch)**: Home (both feature sets) and
  Analytics render byte-identical to `finish-credits-20261211-1641` in Hebrew and
  English, empty and populated (checked by rendering both builds). A 1.12.0 backup with
  a layout restores in the working-branch build (layout key skipped), and a working-
  branch backup restores here as the original Home; new tests for newer files (unknown
  key, section and layout format never fatal). New `HomePerformanceTests`: scrolling Home
  never re-runs its body, editor off or on (fails if the old per-frame state write comes
  back); three full pages decode + resolve in ~0.3 ms and draw in ~0.15–0.4 s on the
  test Mac. "הוספת ווידג׳ט" spelled like the rest. Review checklist in §25.

- **Self-review fixes**: scrolling Home no longer redraws the whole screen every
  frame (scroll tracking moved out of view state — this also applied with the editor
  off); the stored layout is decoded once per change instead of hundreds of times per
  redraw (smooth drag with three pages); a layout the user chose that matches an
  earlier default is no longer reset (format 4); a page whose widgets "What to show"
  hides says so instead of "Home is empty".
- **Gallery**: search, "כרטיסים" / "ווידג׳טים" sections, previews at their real size
  with your own numbers, and what's already on Home listed dimmed with "כבר בבית".
  Title "הוספה לבית".
- **Pages**: an empty extra page can be deleted from its own hint; deleting a page
  with widgets asks first; without Pro, edit mode shows a "עמודי בית נוספים" Pro entry
  (nothing while the subscription is off). Adding a page stays in edit mode's "+".
- **Card titles** (for proofreading): "מעקב מים", "צום לסירוגין", "התובנות שלכם".

- **The original Home is the default** (user's call): with the editor on, a Home never
  edited is the original Home card for card — same views, order, spacing and live
  banners at the bottom (a render test compares it pixel for pixel with the editor
  off). Water, fasting and insights joined the gallery's "כרטיסים" as their original
  cards; the 19 widgets stay under "ווידג׳טים". Untouched earlier defaults (format 1,
  2 and the nutrition-plus-widgets one) read as the original Home; "איפוס" goes back
  to it. A drag let go outside any target no longer leaves the widget faded. "בטלו".
- The water and fasting widgets' buttons sit as a small round button in the widget's
  top corner (full buttons under the value only on big widgets), so they never cover
  "0 כוסות" or the timer; the original water card keeps its own natural height.

- **The nutrition card is back** (user's call): calories with the protein / carbs / fat
  bars, exactly as before, is the default top of Home again and a "Cards" choice in
  the gallery ("קלוריות ומאקרו", big adds the macro rings). The single calories /
  protein / carbs / fat widgets stay in the gallery, next to the card or instead of it.
  The other old cards (schedule, quick stats, Apple Health, macro rings) are gallery
  cards too; `showsCombinedHomeCards` is gone. Layout format 3: a format 2 layout whose
  split nutrition rows are untouched folds back into the card; changed layouts stay.

- **One widget per metric** (§25 H2, free, `showsHomeEditor` = off): the combined cards are
  split — calories, protein, carbs, fat, water, today's plan, next workout, fast timer,
  workouts, streak, sleep, last night, weight, weight trend, steps, active energy, heart
  rate, insights, quick log. The gallery draws each widget as it will look. The old
  combined cards are parked behind `showsCombinedHomeCards` (off); with the editor off
  Home still draws them exactly as before.
- **Rows** (H3, free): Home is rows of 1–3 widgets with widths split automatically.
  Dropping into a row of two shrinks them and adds the third; dragging one out lets the
  rest grow; a full row sends the fourth to a new row; dropping between rows makes a new
  row. Rows re-pack live under the finger with a spring. **Big** (גדול / רגיל in the
  widget's long-press menu): alone at double height; dropping onto it turns it regular.
- **Widget design**: four layouts per widget (⅓, ½, full, big), each with the value and
  unit, goal and progress, what the number means and a tiny trend; 20 pt rounded
  containers, an icon and accent per category, leading-aligned like iOS widgets; no cut
  text, no empty boxes. Shared module `WellnessWidgetsUI` for the iOS widgets to reuse.
- **Clean edit mode**: a minimal top bar ("+" with add widget / add page / reset, and
  "סיום"), a small "−" badge, a long-press menu (size, settings, move to page, remove).
- **Pro** (`proCustomHome` = off): extra pages and per-widget settings (show what's left,
  hide the trend). Sizes are no longer Pro.
- **Data**: layout format 2 in preferences, format 1 layouts migrated automatically;
  backup 1.12.0 (a 1.11.0 file's layout is migrated on restore).
- **Polish**: every widget is exactly its slot's height and falls back to a shorter
  form (never clipped, never a taller row) — long Hebrew numbers and units go under
  the value at ⅓ width; a muted "—" and one line of why on day one; change text in the
  primary colour (readable yellow-accent widgets in light mode). Edit mode: "Removed ·
  בטל" undo toast, auto-scroll while dragging near the top or bottom, Reduce Motion
  (fades instead of springs and jiggle), VoiceOver "Join the row above" and "Own row".
  Lock Screen forms (`HomeWidgetAccessoryView`: circular, rectangular, inline) for the
  iOS widgets.
- **Simulator review fixes**: ⅓-width goal widgets (protein, carbs, fat…) show the
  value, the bar with "מתוך X" and "נותרו X" / "היעד הושג" — no empty gap; the last
  row scrolls clear of the floating "+" and page dots; the insight steps down its type
  size instead of scaling (no text past the edge).
- **For the iOS widgets** (`homeWidgetIsWidgetKitHost`): fills the system's size, a
  running fast counts live, `widgetAccentable` parts and no accent-on-accent fills in
  tinted / accented Home Screens; Lock Screen forms with a live fast and
  `AccessoryWidgetBackground`.
## 2026-12-14 — Every Home widget on the iPhone Home Screen and Lock Screen (hidden)

- **Home Screen** (§25, `showsHomeEditor` = off): 15 widgets in the iOS gallery, each with
  a Hebrew name and description — calories, protein, carbs, fat, water, steps, sleep,
  weight, weight trend, next workout, today's workouts, streak, last night, fasting timer,
  quick log. Small and medium free; large with Pro Custom Home. Hidden areas and Pro follow
  the app; a placed widget whose feature is off says so instead of going blank.
- **Lock Screen**: calories ring, protein, water, steps, fasting timer, next workout and
  streak as circular / rectangular / inline. The old calorie and streak Lock Screen
  widgets leave the gallery once these show.
- **Buttons**: +1 glass (water, quick log), start / stop fast (fasting timer, quick log),
  meal and weigh-in links (quick log). Taps show at once and reach the app's data when it
  next opens.
- The widget snapshot now carries steps, last night's sleep, weight and its 30-day trend,
  next workouts, today's workouts and the fast; it refreshes on Health, weight and fasting
  changes too.

## 2026-12-13 — Custom Home on the widgets (hidden)

- **Widget buttons** (§25 H6, free, `showsHomeEditor` = off): "עוד כוס" (+1 glass, only
  while water tracking is on) and "שקילה" (opens the weigh-in) on the Today widget, a ✓
  "Mark done" for today's next item on Next Up. Taps show on the widget at once and reach
  the app's data the next time it opens. Respects "What to show".
- **Widgets you configure** (§25 H5, Pro, `proCustomHome` = off): "Today, your way" — pick
  calories / macros / water — and a new "My stats" widget (small, medium, large) with up to
  4 stats. Not in the widget gallery while the flag is off or Pro is locked; the free
  widgets are unchanged.

## 2026-12-13 — Custom Home: edit mode, card gallery, sizes and pages (hidden)

- **Edit mode** (F6 H1, `showsHomeEditor` = off): long-press Home or "Edit Home" in the
  new floating + → cards wiggle; drag to reorder, "−" to remove, "Add card" opens a
  gallery, "Done", and "Reset" with a confirmation. Haptics on pick-up and drop;
  VoiceOver actions Move up / Move down / Remove. An empty Home shows a hint and "+".
- **Card gallery** (H2, free): every Home card plus seven new ones — macro rings, next
  workout, workout streak, last night's sleep, 30-day weight sparkline, Apple Health
  steps, quick log (meal / glass of water / weight). Cards of an area hidden under
  "What to show" leave Home and the gallery and come back in place.
- **Sizes and pages** (H3/H4, Pro `proCustomHome` = off): small (two per row, right to
  left in Hebrew), medium, large; up to 3 pages with swipe, page dots, rename and delete.
  Without Pro: every card medium, pages 2–3 kept but hidden, a Pro-badge entry in edit mode.
- Cards whose own switch is off (water, fasting under "What to show") leave Home in edit
  mode too, kept in the layout; a card with nothing to show yet gets a one-line placeholder
  in edit mode, never an empty box.
- Live workout / sleep banners move to the top while the editor is on. Editor off = Home
  exactly as before. Layout in preferences (`home_layout`, no schema change); backup
  format 1.11.0.

## 2026-12-13 — Fasting timer and body measurements (Pro, hidden)

- **Intermittent fasting** (F5, `proFasting` = off): start / end a fast with 16:8, 18:6,
  20:4 or custom (12–24 h), a Home card with a ring, a "fast complete" notification and a
  history with streak. Own switch under "What to show".
- **Body measurements + progress photos** (F5, `proMeasurements` = off): five sites in cm
  and up to 4 photos per entry, a trend chart on Analytics. Photos stay on the device —
  never uploaded, never in iCloud or the backup file.
- Data: schema 5.0.0 (two new tables, lightweight migration); backup format 1.10.0.

## 2026-12-13 — Reminders from the Apple Watch

- **Watch actions through the iPhone** (P2, no Watch app): reminder buttons now cover
  every answer — meal "אכלתי / נודניק 10 דק׳ / דלגו היום", workout "התחילו אימון /
  התאמנתי / נודניק 10 דק׳ / דלגו היום", sleep "התחילו שינה / נודניק 30 דק׳ / דלגו
  הלילה". iOS mirrors them to a paired Watch; all but "Start workout" run without
  opening the iPhone app. "Skip" skips today only; "התאמנתי" marks the workout done.
  Button words come from the string catalog; routing is fast-tested.
- **Live Activities in the Watch Smart Stack**: the workout shows rest countdown (or
  the exercise) with "מנוחה / פעיל" and the set count; sleep shows time asleep and
  since when.

## 2026-12-13 — Release-mode tests

- **Release test layer** (BR-3 gap): `tools/test.sh release` runs the SwiftData suites
  from an optimised build; `tools/test.sh full` = fast + release; CI runs it. A new
  per-table round-trip test fails in Release if the BR-3 crash comes back.

## 2026-12-13 — "What to show"

- **Choose your areas** (L14): Settings → "מה להציג" turns Meals, Workouts, Sleep, body
  weight, schedule, insights, water and vitamins on or off. A hidden area disappears
  everywhere (tab, Home, Analytics, widgets, Live Activities) and its reminders stop;
  data is kept. Onboarding asks "what do you want to track?" and skips unneeded steps.

## 2026-12-13 — Release crash fix, Tzameret foods

- **Crash fix** (BR-3): the release app no longer crashes at launch or at the end of
  onboarding (an id lookup that only broke in optimised builds).
- **Tzameret foods** (L5): 4,153 Ministry of Health foods in the catalog, 3,865 with
  household measures (slice, cup, spoon); Hebrew-spelling-tolerant search; credit
  "מאגר צמרת, משרד הבריאות" in the food screens, Settings → About and the privacy page.

## 2026-12-13 — Recipe builder

- **Your own recipes** (L11): build a dish from foods with amounts, set servings (and
  optionally the cooked weight), see nutrition per serving and per 100 g; log it by
  serving or by grams. Edit, duplicate, delete. From Meals → + and from food search.
  Logged meals never change when a recipe is edited. Backup format 1.9.0.

## 2026-12-13 — Food search online, rating prompt, share cards

- **Search more products online** (L10): when our list has fewer than 3 matches, one tap
  searches Open Food Facts by name (Israeli products first); only the search text is
  sent; the result opens in the food editor for review.
- **Rating prompt** (L9): Apple's review sheet after a new personal best, the week's
  training goal, or the 7th logged day — never in the first 3 days, onboarding or a
  workout; at most once per version and 3 times a year.
- **Share cards** (L12): last 7 days from Analytics (calories and weight off unless
  turned on) and a new personal best from the finished workout; an image, no link.
- Store texts: option A chosen, review notes ready (L8, L13).

## 2026-12-13 — Hebrew from the first launch

- A new user with an iPhone set to English now sees the app in Hebrew from the very
  first launch (it used to show the welcome screen and onboarding in English) — BR-2.
- DEBUG `--all-features` switch to test every feature that is built but hidden.

## 2026-12-13 — Built ahead, hidden behind feature flags (all off)

- **Pro subscription** (`proSubscription`): StoreKit 2, monthly ₪14.90 / yearly ₪89.90
  with a 7-day trial, paywall only from a locked feature or Settings → Pro, restore,
  30 days free for early users.
- **Smart progression** (`proSmartProgression`, Pro): the plan updates weights / reps
  from what was logged, deload weeks, "your plan adjusted" note and history.
- **Deep insights** (`proDeepInsights`, Pro): twelve-week insights across food,
  training and sleep, and a monthly report.
- **Water tracking** (`showsWaterTracking`, free): Dashboard card, goal, widget,
  backup, optional Apple Health. Schema V4.
- **Nutrition-label photo** (`showsLabelScan`, free): on-device reading when a barcode
  isn't found.

## 2026-12-13 — Home exercises

- **16 band and bodyweight push/pull exercises**, so home plans (even with a shoulder,
  elbow or knee injury) no longer repeat the same exercise; added to existing installs.
- Plan-quality test now strict over 1,260 combinations (bodyweight and bands included).

## 2026-12-12 — Swap exercise, better plans, smoother workouts

- **Swap exercise** in a workout and in the template editor: same movement, fits your
  equipment and injuries; in a workout it can also change the plan.
- **Plan quality:** all 1,008 days × goal × equipment × length × injury combinations
  are tested — distinct A/B days, squat / hinge / push / pull covered, sessions fit the
  chosen length, nothing contraindicated.
- **14 new gym exercises** (dumbbell and machine presses, rows, hack squat, leg
  extension and curl…), added to existing installs too.
- **Workout session:** an overview to jump between exercises, "up next", a finish
  recap, form cues and warm-up sets, ±2.5 kg buttons; no timed cardio inside strength days.

## 2026-12-12 — Barcode scanning, copy a day, Shabbat mode, weekly summary

- **Barcode scanning** in the food picker and food editor: your own foods first, then
  Open Food Facts (only the barcode number is sent); a product found online opens the
  editor for review; not found or offline → manual entry with the barcode saved. Privacy
  policy, site and store listing updated. Editing a food no longer drops its barcode.
- **Copy a day or a meal** to any date; an empty day offers to copy the previous day.
- **Shabbat mode** (off by default): no reminders Friday 16:00 → Saturday 20:00,
  editable; reminders inside are skipped, the rest timer isn't affected.
- **Weekly summary** (on by default) Saturday 21:00, after Shabbat: workouts, average
  calories on complete days, weight change; skipped in weeks with under 3 logged days;
  numbers hidden on the lock screen.
- Notification settings: lead times and rest time through catalog keys, plural Hebrew
  action buttons, accurate quiet-hours text.

## 2026-12-12 — Onboarding, workout plans, quick add, Pro hold-backs

- **Onboarding** redesigned: welcome screen, goal first, "Fill from Apple Health",
  skippable equipment / diet / injury steps, a plain summary ("your day: X kcal, Y g
  protein") with the week's plan, a reminder soft-ask before the system prompt, and a
  "your plan is ready" sheet with a first action. Equipment, foods to avoid and injuries
  are now editable in Profile settings.
- **Session length** 30 / 45 / 60 minutes (default 45) shapes the generated workouts.
- **Workout plans:** beginners see "find your weight — start light" on a lift's first
  time; templates get known split names (full body, upper / lower, push / pull / legs)
  and three "why this plan" lines; progression advice now matches the app (+2.5 kg).
- **Quick add:** log calories (and optional macros) without picking a food. Schema V3
  (food barcode, quick-add name), backup format 1.7.0.
- **Pro hold-backs (FF):** the custom theme editor (`proThemeEditor`) and Vitamins &
  minerals (`proMicronutrients`) are hidden in the free app; preset themes stay.
- **One "Delete all my data"** under Backup replaces the two delete buttons (FR-E).
- **Send feedback** in Settings opens Mail with app version, iOS version and device.

## 2026-12-12 — Insights you can trust and act on

- **BR-1 fixed (I-1):** calorie and protein insights only count days that look fully
  logged (2+ meals, or at least half the calorie target). A breakfast-only week no longer
  says "calories are low"; a genuinely low week still does.
- **Kind tone (I-4):** a win (personal best, streak) is always shown first. The
  low-calorie text now encourages eating enough; a fat-loss week under 85% of target is
  no longer counted as a "perfect" streak day.
- **New users (I-3):** with too little data the card says "Getting to know you — log N
  more days…" until the rules have three days, then "keep logging…" with no timing
  promise, until 14 logged days.
- **Not relevant (I-5):** long-press an insight to hide it for 7 days (same kind and same
  exercise/muscle); the next insight takes its place. Stored on the device only.
- **One tap, one action (I-2):** protein → add a meal, calories → meals, sleep → sleep
  tab, plateau / neglected muscle → workout templates, volume → workouts, wins → analytics.

## 2026-12-12 — Roadmap rewritten as a launch plan

- `docs/ROADMAP.md` is now phased: consolidate → ready to launch → free v1.0 → learn →
  start charging → Watch app and trainer platform. Flutter-era items removed; the old
  file is archived as `docs/archive/ROADMAP_2026-12.md`.
- Dropped as already done in Swift: more exercises (old I1; the catalog has 115).
- Trainer platform pricing decided: the trainer pays per trainee, the first trainee is
  free (`docs/TRAINER_PLATFORM_PLAN.md` D21, §1a).

## 2026-12-12 — Ready for the store: privacy, accessibility, listing

- Settings → **Privacy & legal**: the privacy policy and the accessibility statement in
  Hebrew, shown in the app (works offline), plus a "not medical advice" note (also in About).
- `tools/build_legal_site.py` builds the same texts as web pages in `site/` (support,
  privacy, accessibility) for the App Store links.
- `docs/STORE_LISTING.md`: name, subtitle, keywords, description, privacy answers, review
  notes — ready to paste into App Store Connect.
- Accessibility: new audit test over every screen; low-contrast grey text, small tap
  targets and cut-off nutrition values fixed (A11Y-20).

## 2026-12-12 — Faster with a year of data

- Opening a meal to edit reads that meal only (was every meal ever): ~400× faster with a
  year of data (PERF-1).
- A workout's "last time" reads only that workout's exercises (~5× faster); Analytics
  reads all-time history once per visit, not on every range switch (PERF-2).
- Calendar: the completion lookup is built once per change; returning to the app no
  longer rebuilds every reminder when nothing changed (PERF-3).
- Roadmap: barcode scanning planned as Epic Q (not started).
- Calendar shows what was logged: past days list the meals, workouts and nights you
  logged; one made from a plan item ticks that item instead of appearing twice
  (CAL-20).
- Past plan items that weren't done show as "Missed" (CAL-21).
- Editing a repeating event from a later day asks "from this day on" or "all days";
  from this day on leaves the past as it was (CAL-22).
- Demo data: the plan starts a year back and the logs are made from it (CAL-23).
## Unreleased

### Watch actions, three test-suite issues, a screenshot tour (2026-12-11, finish-credits run)

- **Reminders work from the Apple Watch**: "Ate it" (logs the planned meal), "Skip today",
  snoozes and start / stop sleep run in the background — no app opening, so they work
  from the wrist and the lock screen. Only "Start workout" opens the app.
- **Watch Smart Stack**: the workout (set, rest countdown) and sleep Live Activities have
  a compact Watch layout.
- **TS-4** demo data is never dated in the future; **TS-5** cancelling an event's
  reminders can't touch another event whose id extends it; **TS-6** one calendar
  everywhere, the occurrence store is required. `swift test` has no known issues left.
- **L6** a big muscle never trained now shows up in the "neglected muscle" insight.
- **ARC-9** the body-weight sheet uses the app's shared store.
- **Screenshot tour** (`UITests/ScreenshotTourTests`, DEBUG `--tour <name>`): every page,
  sheet, add menu and long-press menu as PNGs, for visual review.

### iCloud-ready store (2026-12-11)

- Schema 2.0.0: unique constraints dropped and a default on every attribute, so the
  store can mirror to iCloud (CloudKit). Existing data upgrades in place (1.0.0 frozen,
  lightweight migration, tested from an on-disk 1.0.0 store).
- `deduplicate()` merges copies of one id; `CloudKitSchemaTests` keeps the schema legal.
- Sync itself stays off (`ReleaseScope.syncsToICloud`); switch-on steps in
  `docs/ICLOUD_SYNC.md` (needs the paid developer account).

### Apple Health and Apple Watch (2026-12-11)

- **Settings → Apple Health** connects (one permission sheet) and disconnects. Off until
  the user connects; a Dashboard card offers it once ("Later" hides it).
- **Reads** (iPhone + Apple Watch): steps, active calories, exercise minutes, resting /
  latest heart rate, workouts (with calories, distance, average heart rate), sleep, weight.
  A year of history, refreshed on launch, on foreground and on pull-to-refresh.
- **Writes**: finished workouts (strength training, shows in Fitness), new weigh-ins,
  finished nights.
- **Shown**: Dashboard "Today's activity" card; Workouts "From Apple Health" section;
  the Watch's recording (kcal, heart rate) on a finished session; Health nights in Sleep
  (read-only, heart icon); Health sleep and weight feed Analytics, insights and the
  suggested calorie target.
- **Nothing counted twice** (`HealthMerge`): the app's own writes are skipped on read, a
  logged night or same-day weigh-in wins over Health's, and a Watch workout that overlaps
  a logged session by at least half is that session.

### Finish without confirming, long-press everywhere, icon quick actions (2026-12-11)

- **Finish workout** ends the session at once; the "Finish workout?" dialog is parked
  (`ReleaseScope.confirmsFinishWorkout`).
- **Long-press menus** on calendar events (edit, done / not done, delete), sleep entries,
  weigh-ins, exercises and foods (edit, delete), today's planned workouts (start, mark
  done), recent workouts (repeat, delete) and completed-set chips (edit, delete).
- **App-icon quick actions:** New meal, Workouts, Sleep, Calendar (via `PendingDeepLinkStore`).
- **Xcode 27:** SwiftPM now compiles `.xcstrings`, so the catalog audits read the source
  file (`CatalogSource`).

### Floating add button, centered layout, meal long-press menus (2026-12-10)

- **Floating "+"** above the tab bar (leading side, over Home) on Meals, Workouts and Sleep
  replaces the toolbar add/list buttons. Meals: quick meal, from template, new meal
  template, new food, meal templates, food catalog.
- **Centering pass** — summary cards, card titles and single actions centered; lists and
  forms unchanged. Full record: `docs/UI_ALIGNMENT.md`.
- **Meals long-press:** eaten meal → add food, log again, delete (a deleted plan-linked
  meal puts the plan back to planned); planned meal → log, add food, delete (this day /
  every day for repeating plans).
- **Meals bars** always show the picked day, at Dashboard size.

### Hebrew-only first release, equal nutrition bars, daily menu (2026-12-10)

- **`ReleaseScope`** (`WellnessServices`): features left out of the first release are
  parked behind flags, not deleted.
- **Hebrew only** (`hebrewOnly`): the interface language is pinned to Hebrew at launch (app
  and widgets), the onboarding language step and Settings → Language are hidden, and an
  existing English install has its content switched to Hebrew once. BMR/TDEE labels
  translated.
- **Dashboard:** the big calorie figure and its wide bar are parked (`showsCalorieHero`);
  calories, protein, carbs and fat are four equal bars (`NutritionBars`).
- **Meals:** the same bars in a compact 2×2 grid replace the totals row. "Planned Meals" and
  "Meals Eaten" are one section, **Daily Menu** (התפריט היומי): eaten first, then still
  planned, each with a circle that logs it. A planned meal already logged no longer shows twice.

### Branch 6: solo app, insights, adaptive target (2026-12-01)

- **Coaching layer removed** from this branch (trainer roster, invites, join code, start-path
  chooser, viewing store, `WellnessTrainer`). First launch goes straight to onboarding.
  The work is kept on `5.5`.
- **Insights shown.** The existing engine (plateaus, records, protein shortfall, calorie
  drift, volume drop, sleep debt, streaks, neglected muscles) now feeds a card on the
  Dashboard and Analytics.
- **Adaptive calorie target.** Four weeks of intake against the weight trend estimate real
  expenditure; a Dashboard card offers the resulting target (Apply / Later).
- **Workouts:** each set shows last session's matching set; the first set starts from last
  time, +2.5 kg when every rep was hit.
- **Meals:** recent foods at the top of the food picker (at the last amount used) and
  "Log again today" on logged meals.
- **Fixes:** rest-timer settings are real (FR-A); one 30–300 kg weight range (FR-B); body
  weight on the Dashboard instead of the Sleep toolbar (FR-C); failed workout deletes roll
  back (TS-1, TS-2); legacy zone-less backup dates keep their date (TS-3).

### Test suite rebuilt (2026-10-04, branch 5.5)

- **Eight layers, one command.** `tools/test.sh fast | coverage | tz | e2e`; the layers and
  rules are in `docs/TESTING.md`. 545 → **902 tests**, ~15 s on the host.
- **Shared support target** (`WellnessTestSupport`): fixed clock and dates, fixtures, a
  store harness on in-memory SwiftData, fault-injecting stores, a recording notification
  center. The seven copies of `at()` and the per-file `makeStore()` helpers are gone.
- **Store contract suite.** Every method of the 11 store protocols runs against SwiftData
  and the in-memory double. The scheduled-event double allowed duplicate ids and had no
  tombstones; it now matches SwiftData.
- **Feature stores and services on real SwiftData** with a fixed clock; the suite passes in
  UTC+14 and UTC−8. Notification scheduling, the 64-request cap, the demo seed and the
  widget snapshot store are covered for the first time.
- **Screen render tests.** Every route, sheet and trainer screen is hosted off-screen in
  Hebrew RTL and English LTR, with empty and populated data.
- **Golden corpus** moved into the test target; every file is replayed. Three files were
  regenerated for documented fixes (DOM-4, CAL-1/CAL-10, DOM-2); `analytics.json` was deleted.
- **One file per production type**; the fix-batch files and the 1,280-line trainer file are split.
- **UI audit tests reviewed by mutation.** 32 that could not fail, duplicated a generic
  scan or checked dead keys were removed; 8 were strengthened.
- **Gates.** A hygiene test bans the wall clock, ambient calendars, shared defaults, fixed
  sleeps and doubles outside the contract suite. CI enforces per-module coverage floors.
- **Coverage** (lines): Services 60 → 96%, Stores 76 → 90%, Persistence 86 → 99%,
  Domain 90 → 98%, Models 87 → 93%, Sync 93 → 99%, UI 0.4 → 67%.
- **Production seams** (no behaviour change): injectable clock in `WorkoutFeatureStore` and
  `CalendarFeatureStore`; `NotificationCenterClient` behind `NotificationScheduler`; `now` and
  `historyDays` on the demo seed; injectable defaults on `WidgetSnapshotStore`; the rest
  alert's scheduler comes from the environment.
- **Bugs found, not yet fixed:** TS-1…TS-6 in `docs/ISSUES.md`.

### Vitamin data from USDA, goals verified (2026-10-01, branch 5.5)

- Food values for **211 of 235 foods now come from USDA FoodData Central (SR Legacy) lab
  data** (2,841 values), each traceable by FDC id. The other 24 foods (Israeli products,
  mixed dishes, supplements) are marked estimates. The earlier from-memory values had a
  median error of 0–4% against USDA.
- Daily goals and upper limits checked against the published Dietary Reference Intakes for
  every age group and sex, and pinned in a test.
- The detail screen states how much of the logged calories rest on USDA data.
- `tools/nutrition-data/` rebuilds the data file from the USDA download.


### Vitamins & minerals: Perfect level, vitamin A limit, crash fix (2026-10-01, branch 5.5)

- **Five statuses**, with a tight "Perfect" band:
  - Low: under 80% of the goal;
  - On track: 80–99%;
  - **Perfect: 100–150%**;
  - More than needed: above 150% and still safe;
  - Over limit: above the safe upper limit.

  For sodium, Perfect means at or under the ideal level (1,500 mg). The card shows
  "Perfect: N of 14" and a "More than you need" line.
- **Vitamin A's upper limit now counts only preformed retinol** (animal foods and
  fortification). Provitamin A from vegetables no longer raises a false "over the limit".
- **Crash fixed.** Opening Meals with the toggle on crashed when the data file was
  missing from the bundle (a stale incremental build). The loader now fails soft, and
  "no vitamin data for these foods" is its own state.

### Vitamins & minerals tracking (2026-10-01, branch 5.5)

- **Setting:** Settings → Nutrition → **Track vitamins & minerals** (off by default).
- **Meals card:** when on, Meals shows a card with what you need more of and what's over
  the limit. It follows the Day/Week mode.
- **Detail screen:** 14 nutrients, each with amount, goal, progress and status, grouped
  into Vitamins (A, C, D, E, K, B6, B12, folate) and Minerals (calcium, iron, magnesium,
  zinc, potassium, sodium).
- **Suggestions:** low nutrients suggest foods richest in them that fit the profile's
  diet and allergens.
- **Goals from the profile:** age and sex set the daily goals (US/Canada Dietary Reference
  Intakes) and the safe upper limits. Sodium is a ceiling. "Other" sex takes the higher
  need and the lower limit.
- **Data:** approximate per-100 g values for all 235 catalog foods
  (`food_micronutrients.json`). Custom foods have no vitamin data, so the screen shows
  what share of calories the numbers cover.
- **Disclaimer:** shown in-app (estimates, not medical advice).


### Analytics: strength and body-weight progress (2026-09-30, branch 5.5)

- **Strength card (new):**
  - pick a lift and see its top-set weight or estimated 1RM over the period;
  - Latest, Change and Best, with a 🏆 New record when the period beats all earlier history;
  - links to the full per-exercise list.
- **Body weight:** a smoothed 7-day trend over the weigh-ins, change over the period
  (green when it moves toward the goal, never red), and rate per week.
- **Goal lines:** the calorie target on the nutrition chart, and the sleep goal on the sleep chart.
- Card order: nutrition, training, strength, body weight, sleep.
- Further ideas recorded as FR-4 (Definition).


### Advanced Theme (2026-09-30, branch 5.5)

- Settings → Appearance → **Advanced Theme**: edit accent, background, cards, the nutrition,
  workout, sleep and body-weight colours, and the protein/carbs/fat colours, separately for
  light and dark. A live preview renders the mode being edited.
- Built-in palettes:
  - **Classic** (the original look, unchanged);
  - **Bright & playful** for kids and teens: Ocean, Blossom, Lavender, Sunny;
  - **Calm & classic** for adults: Forest, Graphite, Midnight Gold, Sand.
- Editing any colour forks the selected palette into a **Custom** theme, so presets never
  change. The theme choice is included in backups.
- A readability check warns when text or buttons wouldn't stand out (WCAG contrast). A
  test holds every built-in palette to it.
- Category and macro colours now come from one place. Before this, carbs were orange on
  some screens and green on others.


### Branch 5.5: full-repo audit fixed (2026-09-28 → 2026-09-30)

A full audit (`docs/DEBUG.md`: about 140 findings plus architecture and gap reviews) and
its fixes. 513 tests (was 290), 0 build warnings, CI added.

**Core flows that were broken**
- Generated weekly workouts no longer render a day late (weekday convention unified, Sunday = 1).
- Completing or deleting one day of a recurring event affects only that day (per-occurrence records).
- Notifications:
  - the generated plan is scheduled, and recurring events repeat;
  - permission is requested at the end of onboarding;
  - snooze really delays;
  - every action button works;
  - reminders are rescheduled on launch, foreground, changes and background refresh;
  - notification text is in Hebrew.
- Edits no longer silently lose data: meal-template items, meal-event foods, favorites,
  links and created dates all survive.
- Dashboard and Analytics count meals on the day they were eaten.
- Workouts:
  - enter the actual reps and weight, and edit or delete logged sets;
  - the rest timer is date-based and alerts in the background;
  - one open session at a time;
  - scheduled workouts complete their event.

**Nutrition and safety**
- Vegan, vegetarian and pescatarian filtering works; keto (~40 g carbs) and paleo are real.
- Hebrew plans get isolation exercises; bodyweight-only users no longer get loaded barbell work.
- Under-18 and underweight users get no calorie deficit; there's an "Other" sex option;
  macros never exceed the calorie target.
- Sesame allergen added.

**New and completed features**
- Body-weight logging (sheet, store, Siri intent).
- Editable nutrition goals.
- Theme and accent colour.
- Sleep goal.
- Calendar Week and Day views, with a weekend tint.
- Global Day/Week summaries.
- Workout history and per-exercise progression with PRs.
- Working backup export, import and Delete Everything.
- Widgets fed with real data.
- Live Activities (workout with rest countdown, sleep).
- App Shortcuts surfaced.
- Deep links and background refresh.
- A store-recovery screen instead of a launch crash.

**Engineering**
- VersionedSchema plus migration plan; indexes; batched joins.
- Content-only updates.
- Server-stamped sync clock and sync correctness fixes.
- The in-memory test doubles now match SwiftData.
- Golden-corpus replay.
- Localization tests that actually scan call sites.
- Hebrew plural rules.
- iPhone-only, privacy manifest, version settings, Swift 6 project setting.
- Flutter folders untracked, superseded docs archived, TESTING/RELEASE/REPO_GUIDE rewritten for Swift.


### Trainer platform groundwork — T1a + sync/trainer domain (2026-09-04)

Branch `trainer-platform`. Local-only; no backend yet.

**Sync-ready persistence (T1a):**
- Sync envelope on all 14 SwiftData models; soft deletes replace hard deletes
- Every read filters tombstones through a single choke point
- Insert revives a tombstoned id rather than duplicating it
- `purgeTombstones(olderThan:)`; reset primitives stay hard deletes by design
- Two-container architecture: the user's own store plus a wipeable viewing store

**New modules:**
- `WellnessSync` — last-write-wins with conflict notes, dependency ordering,
  orphan dropping, commit-visibility cursor, durable coalescing outbox
- `WellnessTrainer` — capabilities/presets with enforced invariants, coach
  changes with supersede + pending overlay, roster verdicts, client activity,
  Crockford base32 invite codes

**UI:**
- Start-path chooser (solo / coached / trainer) as the first-run screen
- Trainer roster with triage ordering, client detail showing missed work and
  off-plan activity separately, invite generation with QR
- 61 new localization keys, en + he

**Fixed:** `HebrewLocalizationQualityTests` checked the key rather than the value
for format specifiers; replaced its tolerance count with an explicit allowlist.

**Tests:** 164 → 265, all green.

### Native Swift app — Flutter removed (2026-08-21)

Branch `swift`. Clean-room rewrite from Flutter/Dart to 100% native Swift.

**What shipped:**
- Swift 6.2, SwiftUI, SwiftData, WidgetKit, ActivityKit, AppIntents
- Zero third-party dependencies
- 7-module SPM package (WellnessKit): Models → Domain → Catalog → Persistence → Services → Stores → UI
- All screens: Dashboard, Meals, Workouts, Sleep, Calendar, Analytics, Settings, Onboarding
- 9 widgets: Today, NextUp, Week, Streak, 3 Lock Screen, 2 Live Activities (workout + sleep)
- 4 Siri Shortcuts with en/he phrases
- 915 localization keys × 2 languages (String Catalog)
- 46 Swift tests green, xcodebuild clean on both app and widget targets
- iOS 26.0 deployment target (Liquid Glass)

**What was removed (this commit):**
`lib/`, `test/`, `integration_test/`, `pubspec.yaml`, `pubspec.lock`, `pigeons/`,
`analysis_options.yaml`, `.fvmrc`, `android/`, `ios/` (Flutter target), `macos/`,
`assets/`, `tool/`, `.github/` (Flutter CI), and all Flutter config files.

All Flutter code remains intact on `rc` and `main` branches and in full git
history. `parity/` (golden corpus + test inventory) is kept as migration evidence.

---

## Flutter era (history below — code on `rc` branch)

### The shipped template library is back, in one language (2026-08-18)

Dropping the built-ins left a three-day user with three workout templates and
three meal templates -- one per training day and per meal slot -- where the app
used to also offer six standing programmes. That reads as content going missing,
and "generate more" is the wrong answer: a push/pull/legs split is not a thing
you fit to a profile.

`lib/data/catalog/starter_templates.dart` holds them as authoring data with both
languages side by side, the same shape as the food and exercise catalogs.
`seedCatalogFor` resolves the pair once and the row keeps a single name, so the
freeze still holds. They are `TemplateOrigin.builtin`, which is back for exactly
this: regeneration must not delete a standing programme when the profile
changes.

A language switch moves them too, but by a different route than generated
templates -- these have stable ids and authored strings, so they are re-resolved
in place, while a generated name is composed from a recipe and a meal slot and
has to be rebuilt instead.

**Settings → "Delete All Templates"** empties both lists and keeps them empty.
Distinct from "Reset all data", which wipes everything and reseeds; this strips
the templates and leaves the catalog and the logs alone, so the app still works
afterwards. Every deleted id goes into the same high-water mark a single swipe
uses, which is what stops the merge below putting the shipped ones back on the
next launch. Calendar events pinned to a deleted template are unpinned rather
than left dangling.

Existing installs get them through a high-water-mark merge on load
(`_mergeNewStarterTemplates`), the same contract the food and exercise catalogs
use: a programme added later reaches people who already onboarded, and one they
delete stays deleted. `starter_template_test` walks every exercise and food id a
template references, because a dangling id renders as a blank line rather than
an error.

### Programs get their accessory work back (2026-08-17)

`WorkoutTemplateGenerator` filled a session with compounds before isolation was
ever reached. A full-body day draws from eight movement patterns and the budget
is seven, so anybody training three days a week got compounds only -- 69
isolation exercises in the library, none reachable -- and the A/B/C variations
came out byte-identical, because the deeper selection rounds they relied on had
no slots left. Splits hid it: a push day draws from two patterns, so accessories
got in by luck.

`_pick` now reserves a third of the session for accessory work, `_SessionPlan`
carries a `variant` that offsets where each session starts in the candidate
lists, and `_allPatterns` is interleaved rather than grouped by area -- that last
one only surfaced once the cap was in place, as a barbell owner losing their
Bench Press to three leg patterns. `Leg Day` in the five-day split also got a
variant: it shares its patterns and muscles with `Lower Body`, so the week was
shipping the same session twice under two names. See ISSUES #109.

**Three device tests were pinning bugs rather than behaviour**, found by running
the full simulator suite. `profile_test` asserted the equipment row rendered
`Dumbbells, Barbell_rack` -- the raw-id fallback -- when `_itemLabel` has mapped
it through the ARB as "Barbell & Rack" for some time, and asserted a Units
section that was deliberately removed with the onboarding unit picker. Both
predate this branch. `nutrition_math_ui_test` hard-coded `248 cal` and `P: 46.5g`
for chips that are now built from the ARB, which only moved the hard-coding into
the test; it reads the keys now. `notification_action_handler_test` took
`getAllMealTemplates().first`, which has nothing to return since the built-ins
were removed -- it builds its own fixture, like the fast-suite tests did.

`primaryMuscle` is an English **id** again, mapped at render by `muscleLabel`.
Translating it in place had been silently breaking the same isolation selection
in Hebrew, for the same reason `unit` stays an id: the programming logic reads
it. That failure was quiet because compounds are chosen by `movementPattern`,
which kept working. The exercise picker was also rendering equipment as raw enum
names (`barbellRack`) instead of labels.

### Content is written in one language, once (2026-08-16)

Branch `rc`.

**Switching the app language used to rewrite the app.** Every content row
carried `name` *and* `nameHe`, and `displayName(AppLanguage)` picked between
them at render time. Flipping Settings to Hebrew therefore renamed every food,
every exercise and every generated template under a user who was midway through
following a plan — and every new row had to be translated at authoring time or
render blank.

Content is now resolved **once**, at seed or generation time, and the row keeps
a single `name`. Chrome still follows the current language; content does not.
`nameHe`, `primaryMuscleHe`, `notesHe`, `descriptionHe`, `displayName()`,
`displayBrand()`, `displayNotes()` and `displayDescription()` are all gone.

**Nothing is seeded before a language is chosen.** `main.dart` builds the
database with `seedLanguage: null`, so a catalog cannot be written in a guessed
language at launch. Onboarding step 0 asks, then calls
`AppDatabase.seedCatalogFor(language)` before either generator runs. The choice
is recorded as `AppDatabase.contentLanguage` and persisted in the snapshot, so a
later catalog addition is merged in the same language as the rows around it.

**The built-in templates are gone.** The six hardcoded workout templates and the
built-in meal templates shipped before onboarding, ignored the profile, and were
the second source of content that had to be kept in sync. `TemplateOrigin` is
down to `generated` and `user`. Onboarding generation is now the only source of
a template the user did not build, which is one place it can come from and one
language it can be in.

Both generators take an `AppLanguage`. `_SessionPlan` gained `nameHe`/`notesHe`
and `MealRecipe` gained `descriptionHe`, so a Hebrew plan is Hebrew all the way
down — session names, progression notes, dish names and blurbs — instead of
Hebrew titles over English notes. `ContentRegenerationService.regenerate` takes
the *current* language: it is the one moment a rewrite is legitimate, because
the user pressed the button asking for it.

**A real bug this surfaced.** `MealTemplateGenerator` resolved recipe
ingredients by matching English food names against the catalog. Against a
Hebrew-seeded catalog nothing matched, so Hebrew onboarding would have produced
**zero meal templates** and reported nothing wrong. Recipes now resolve through
`StarterFoodCatalog` ids, which is language-independent.

**Switching language in Settings moves the content across.** Freezing alone
left a Hebrew UI listing "Chicken Breast" for anyone who onboarded in English,
which is not what "the app is in Hebrew" means. `ContentLanguageService.switchTo`
re-languages the seeded catalog **by id** (so logged meals and set entries are
untouched), regenerates the generated templates in the new language, then repins
and retitles the calendar events that copied their titles from them. Rows the
user renamed, foods they added and templates they built are all left alone —
"edited" is detected by comparing against what the old language seeded, not
guessed. Content still never re-languages *itself*; this is the only path that
moves it, and it runs because someone pressed a row in Settings.

`test/regression/content_language_test.dart` pins the whole contract and
replaces `bilingual_display_name_test.dart`. Five other regression files stopped
borrowing built-in templates as fixtures and now build their own, which is what
they should have been doing anyway.

### Real UIKit, an Apple-shaped calendar, and the Hebrew that was already there (2026-08-16)

Branch `feat/liquid-glass-native-ios`.

**The native presentation bridge was dead code.** `PresentationHostApiImpl.swift`
implements alerts, action sheets, menus, date pickers, share and haptics on real
UIKit; `PresentationHostApiSetup.setUp` registers it at launch; pigeon generates
the Dart. Nothing ever called it. Every dialog and picker in the app was Flutter
drawing an iOS look-alike while the genuine `UIAlertController` sat unused.
`lib/core/ios/native_ui.dart` is the door to it, and rewriting the shared helpers
in `sheets.dart` made every existing call site native for free.

By count: 32 SnackBars became a real `UIVisualEffectView` capsule on the app
window (`BannerPresenter.swift` -- UIKit ships no toast, so the alternatives
were a Flutter-drawn Material bar or writing the iOS one); 12
`showDatePicker`/`showTimePicker` became `UIDatePicker` in a
`UISheetPresentationController`; 12 Material switches became `CupertinoSwitch`;
8 `AlertDialog` + `RadioListTile` pickers became native action sheets; every
`InkWell` became `Pressable`, which also removed the `Material` wrappers that
existed only to give the ripple a surface.

**The calendar reads as Apple's.** Today is red -- the one colour that says
"you are here" on every Apple calendar, and it had been themed to
`colorScheme.primary`, which meant nothing. Event rows became flat,
hairline-separated, time-led rows with a colour capsule instead of rounded cards
with 44pt icon badges. Weekday headings dropped to `S M T W T F S`, the day
header reads "Wednesday, 19 August" (or Today/Tomorrow/Yesterday), and there is
a Today button.

**Onboarding never created the plan** -- `saveProfile()` flipped
`setup_completed`, the router's `refreshListenable` fired, and the wizard was
torn down mid-generation. See ISSUES #103.

**The Hebrew was mostly already written.** Across the Profile page, onboarding,
the meal editor, the calendar and the settings tables, the recurring finding was
ARB keys that existed and were never wired -- 35 of 55 literals on the Profile
page, and all 28 of its picker option labels. ~60 genuinely new strings were
added; the rest was wiring. Generated plans, meal templates, seeded workout
templates, food names, units and brand descriptors now all follow the
language. See ISSUES #102, #107, #108.

**The device suite ran again** after being unrunnable since the native chrome
landed (ISSUES #106), and found three real product bugs on the way (#104, #105,
plus the `InsetRow` overflow).

### Liquid Glass across the app, and nine native-chrome bugs (2026-08-12)

Branch `feat/platform-native-ui`. Two pieces: the native chrome bugs found by
reading the Epic N code, then the glass pass the owner asked for on top.

**Glass was never actually rendering.** A standalone `UINavigationBar`/`UITabBar`
has no scroll view to track, so it never leaves its `scrollEdgeAppearance` — and
that state is transparent. Both bars now assign a `configureWithDefaultBackground()`
appearance to *every* state, which on iOS 26 is Liquid Glass. Separately, the shells
wrapped their scroll view in a `SafeArea`, so content stopped at the bar edge and the
glass had nothing behind it to blur; bar insets now go on the scrolled content.

**Nine bugs fixed in the native chrome**, all pre-existing on this branch:

| | |
|---|---|
| Last row of every screen sat under the tab bar | the native shells dropped the bottom inset entirely |
| Tab bar never followed navigation | `setSelectedTab` was never called from Dart |
| Nav + tab bar floated over onboarding | `setChromeVisible` was never called either; the tab bar also showed on pushed detail pages, unlike the Flutter path |
| Tab labels were hardcoded English | now localized, and re-pushed on language change |
| Hidden bars still reserved their inset | a blank strip where the bar used to be |
| `PlatformChildPage`/`PlatformNavPage` ignored the app theme | rendered on `Colors.transparent` → iOS `systemBackground` |
| Native back button could throw | `router.pop()` with no `canPop` guard |
| Bridge failures were unhandled | the calls fail *asynchronously*; the `try/catch` around them caught nothing — an unhandled exception per page build on the pre-iOS-15 fallback path |
| Deferred chrome sync leaked | a status listener per route popped mid-push, and it pushed first-frame chrome instead of the latest |

**The glass pass** (iOS only — Android keeps the Material 3 shell from Epic N):

- `lib/core/ios/glass.dart`: `GlassLevel`, `GlassSpec`, `GlassTheme`, `GlassSurface`,
  `GlassSheet`, `GlassLayer`, `GlassBackdrop`. One recipe, one file.
- Converted: `AppCard`, `InsetSection`, `_ShortcutTile`, `AnalyticsCard`,
  `PrimaryMetricCard`, `NutritionProgressBar`, the Cupertino-tier nav bar and pinned
  bar, all bottom sheets, the six custom dialogs, and ~15 one-off panels across
  dashboard / calendar / meals / workouts / settings. Nine bare `Card(`s became
  `AppCard`.
- `GlassBackdrop` paints a theme-derived gradient behind content, because blurring a
  flat colour returns the same flat colour — without it the whole pass is invisible.
- **Settings → Appearance → Glass Effect**: Off / Subtle / Full, persisted. Reduce
  Transparency forces Off and drives the native bars opaque through a new
  `setChromeStyle` bridge method, so chrome and content never disagree. This also
  wires `CapabilitiesApi` into Dart for the first time — it had zero readers.
- `docs/archive/PLATFORM_UI_ARCHITECTURE.md` §4 said content must never be glass. That rule
  is now explicitly reversed, with the reasoning and the mitigations recorded there.

**Coverage.** `glass_surface_test.dart` (12); `theme_contrast_test.dart` extended to
every theme × every glass level × the coloured page wash — that is what pins the tint
alphas; `page_smoke_test.dart` gained a second pass that renders all 21 screens on the
**Cupertino shell with glass at full strength** (the entire Cupertino branch had no
coverage before); `shell_guardrail_test.dart` now enforces §10 instead of claiming to.
1100 fast tests green, `flutter analyze` clean.

### The UI design pass: a real Liquid Glass system (2026-08-12)

The glass was everywhere and the screens still looked wrong. An audit found why,
and it was not the glass — it was the system underneath: two conflicting spacing
scales with 86% of paddings written as raw literals, 18 font sizes with no 17pt
slot, 13 corner radii arranged anti-concentrically, six tap heights, and nine
themes whose background and surface were too close for any surface to read at
all. Then Apple's own material said the design was wrong too: glass is the layer
that *floats*, and putting it on content is a listed anti-pattern.

Four decisions, all the owner's: Apple's layer model, real scroll-edge behaviour
piped to native, all nine themes re-derived, full 44pt spec.

**Tokens** — `lib/core/design/tokens.dart`. The iOS type ramp as a `TextTheme`,
so features keep writing `theme.textTheme.bodyLarge` and get iOS Body; one 4pt
spacing scale; `Radii.inner(parent, padding)` implementing Apple's concentricity
rule; Apple's 44pt floor. `UIConstants` now forwards to it rather than holding a
second, disagreeing set of values. **`AppThemeKind.custom` had no `textTheme` at
all** — choosing it silently dropped the whole app onto Roboto's scale.

**Nine themes re-derived** — background → surface → elevated with measured
separation. `dark` and `gold` were *byte-identical* palettes; `dark` had
primary = secondary = tertiary = white; three themes fell back to 87% white for
their hairlines; the light family sat at 1.05:1, where a surface is invisible.
Four new assertions per theme pin all of it and **caught eight real failures**
during the pass — the numbers were set by the tests, not by eye.

**The layer split** — new opaque `ContentSurface` for cards, list groups, tiles,
badges and banners across 22 files. Glass stays on bars, sheets, dialogs,
buttons, chips, the date strip, search and segmented controls. Glass tints from
the *elevated* rung now, so a bar reads as floating above the cards rather than
level with them. `glass_coverage_test.dart` was inverted to enforce the split.

**The scroll edge effect** — new `setScrollEdge` Pigeon call and
`ScrollEdgeObserver`. Bars are bare while content rests against them and gain
the material once anything is underneath, exactly as iOS does. **This is what
finally made the date strip work**: it pins again, bare at rest, glass once
content passes under — the band / no-band / unpinned cycle was three workarounds
for this missing signal.

**Sizing** — 44pt floor across 18 files (24+ controls had been at 36 or 32),
capsule radii for large controls, the tab bar's 86-vs-76 clearance mismatch
resolved to one source, and ~250 spacing literals migrated to the scale.

1168 fast tests green, `flutter analyze` clean.

### Exhaustive glass sweep — every surface and control (2026-08-12)

Third pass, after "still a lot of missing glass". The first two passes converted the
*cards*; this one converted everything else and then made the coverage enforceable.

- **`GlassSurface.tinted`** — a glass pane carrying an accent instead of the theme
  surface, which is the shape every badge, chip, pill, banner and status panel in the
  app already had. Passing the same colour as both tint and fallback is what makes the
  conversion safe: glass off is byte-identical to the `Container` it replaced.
- **36 tinted panels converted app-wide** by a scripted sweep, then reviewed
  individually — dashboard banners and status rows, the workout session header and
  its panels, calendar chips, meal macro strips, sleep tiles, settings badges,
  onboarding option cards, the analytics insight strips, the exercise picker, the
  template editor's break rows and "+ Break" pill.
- **The controls, which had been the real gap**: the search field, the segmented
  control, the filter banner, the whole **date strip** (the day breadcrumb on meals
  and workouts — label pill, both chevrons and Today), `NavBarAction`, the row
  ellipsis menu, and `TagChips`, which stopped being Material `FilterChip`s (a chip
  brings its own opaque surface that cannot be made translucent from outside).
- **All 29 remaining `TextButton`s** across settings, meals, sleep, workouts,
  calendar, dashboard, onboarding and analytics are now glass capsules. The previous
  pass had argued for leaving them as text links; the owner asked for all of them.
- **The colour picker's action bar and value badges**, and the appearance editor's
  info banner and colour rows.

**`test/architecture/glass_coverage_test.dart` is the point of the pass.** It walks
every file in `lib/` and fails on any `Container(decoration: BoxDecoration(color:))`
or coloured `Material(` outside a documented exemption list. It caught three surfaces
this sweep had missed — two in the template editor, one in onboarding — after the
sweep was believed complete. The exemptions each carry their reason: the fallback
glass bar paints the material itself, colour swatches must render the literal colour,
6pt progress tracks and 1px dividers are too thin to hold a material, the swipe reveal
sits *under* its row, and Android's Material shell must never get the iOS imitation.

1129 fast tests green, `flutter analyze` clean.

### Buttons on glass, and the last cards (2026-08-12)

Follow-up pass over every screen: the card sweep had left the *controls* alone.

- **`GlassButton`** in `lib/core/ios/glass.dart`, in two weights. **Prominent** is
  the accent at `prominentTintAlpha` with an `onPrimary` label; **plain** is the same
  surface tint the cards use with an accent label. Both fall back to the solid fill
  they had before when glass is off.
- **`AppButton` (19 call sites) now renders through it**, and gained a `color` for a
  destructive or section-tinted action.
- **24 direct button sites converted** across onboarding (7 Continue/Complete
  buttons), the workout session (Next Exercise / Finish Workout / Complete Set, which
  keep their green, orange and accent tints), nutrition goals, notification settings,
  profile, the event dialog, the weigh-in sheet, the appearance preview and the colour
  picker's Cancel/Apply pair.
- **Filter pills** are buttons too, so `_FilterPill` is now `GlassButton` — prominent
  when selected, plain when not.
- **Last two cards**: the calendar agenda's event rows and the workout session's
  completed-sets panel.

**The contrast test earned its keep.** A prominent button's fill is the accent
*diluted towards the page*, which the existing `onPrimary`/`primary` check does not
cover. Extending it to the composited fill failed immediately on Forest, Sunset and
Lavender at 4.16–4.34:1 — `prominentTintAlpha` went from 0.86 to **0.93** because of
those three numbers, not because of how it looked.

Deliberately left alone: `TextButton` (31 sites — a plain tinted text link is the iOS
idiom, and a glass capsule behind each one is the "soup" the architecture doc warns
about), `IconButton`, and `AppSegmented`/`AppSearchField`, which are Cupertino widgets
taking a *colour* rather than a child and already translucent over whatever is behind
them. 1128 fast tests green.

### Platform-native UI split N0–N8 complete (2026-08-11)

Epic N: branch `feat/platform-native-ui`. All 9 milestones (N0–N8) shipped together.
Build verified on iPhone 17 simulator 2026-08-11.

**N0 – Foundations**: iOS deployment target 13.0 → 15.0; `pigeon: ^22.0.0` added;
`lib/core/platform/` (`ShellKind`, `shellKindProvider`, `Capabilities`);
`test/architecture/layering_test.dart` enforces that domain/data/services never
import platform-detection APIs.

**N1 – Chrome contract**: `lib/shell/platform_page.dart` introduces `PageChrome` and
`ChromeAction` (plain data) with `PlatformPage`/`PlatformChildPage`/`PlatformNavPage`.
All 22+ `AppScaffold` call sites across dashboard, meals, workouts, sleep, calendar,
analytics, and all settings pages migrated. `AppScaffold` stays as the Cupertino
fallback renderer — byte-identical output on iOS. 1031 fast tests pass.

**N2 – Android Material shell**: `lib/shell/material/material_page_shell.dart` —
M3 `SliverAppBar.large`, `NavigationBar` with 5 destinations, `TextButton`/`IconButton`
actions. `theme.dart`'s `_appleize()` pass is now gated to iOS/macOS via
`defaultTargetPlatform`. Android stops shipping iOS chevrons, large-title imitations,
and the `BackdropFilter`-painted tab bar.

**N3 – iOS native tab bar**: Pigeon bridge generated (`lib/bridge/generated/chrome.g.dart`
+ `ios/Runner/Bridge/ChromeMessages.g.swift`). `RootContainerViewController.swift` hosts
`FlutterViewController` edge-to-edge with `TabBarHostController.swift` (native `UITabBar`)
layered over it. `ChromeHostApiImpl.swift` wires the Pigeon `ChromeHostApi`; taps fire
`ChromeFlutterApi.onTabSelected` and `go_router` stays authoritative. `AppDelegate`
boots the engine explicitly and installs the container as window root (iOS ≥ 15 gate).

**N4 – iOS native nav bar**: `NavBarHostController.swift` owns a `UINavigationBar`
with large-title collapse, back button, and trailing action buttons.
`_maybeSyncChrome()` in `platform_page.dart` fires every build, pushing title and
`ChromeAction`s through Pigeon's `setPageChrome` to the native bar.

**N5 – Native presentation layer**: `PresentationHostApiImpl.swift` implements
action sheets, alerts, menus, `UIDatePicker`, `UIActivityViewController` (share),
and `UIFeedbackGenerator` (haptics). `CapabilityReporter.swift` exposes OS flags
(Reduce Transparency, Reduce Motion, Dynamic Type scale, dark mode, glass available).

**N6 – Accessibility + RTL**: `PageChromeSpec` carries `languageCode` and `isRTL`
to the native nav bar. `CapabilityReporter` surfaces accessibility prefs so Dart
can adapt. VoiceOver/Hebrew device check deferred to an attended session.

**N7 – Test/CI split**: `nativeChromeActiveProvider` is a plain Riverpod `Provider`,
overridable per-test to run against both shells. XCUITest lane stub documented.

**N8 – Guardrails**: `test/architecture/shell_guardrail_test.dart` bans hardcoded
`UIColor(red:green:blue:)` in Chrome/Bridge/Presentation layers. N8 SDK adoption
checklist added to `docs/RELEASE.md`.

### Demo data on demand (2026-08-09)

`--dart-define=DEMO_SEED=true` wipes the app and rebuilds it as a known
six-month dataset: the real generated plan for a real profile, 600 meals, 102
sessions, 175 nights, 26 weigh-ins and the scheduled calendar, plus the edits a
generated plan cannot produce (custom breaks, an odd rest, a prescribed weight,
a bodyweight-only row, user-owned content). Fixed random seed, so the same
build always produces the same data and a test checklist can name what each
screen should show.

It then exports and re-imports the whole thing and compares row counts, which
exercises the backup path over a realistic dataset on every build.

### Breaks you can place anywhere in a workout template (2026-08-09)

Asked for as "I want the option to put [rest] wherever I want and how much I
want ... make the break between each set automatically but you also can
disable it", plus smaller cards and swipe-to-edit.

**One switch decides the whole model.** "Customize breaks" is off by default,
which is what every existing template stays on: rest is derived from the rep
count between every set, there is nothing to configure and no break UI at all.
Turning it on reveals the break rows and the button that adds them. Turning it
back off strips any break rows rather than leaving orphans the app would not
render.

**A break is a row in the same list as the exercises** -- `TemplateExercise`
with `isRest` set, `defaultRestSeconds` as its length. That is what lets it sit
anywhere in the order and be dragged like an exercise, and it means ordering,
reordering, backup and export all keep working untouched. Both new fields
(`customRest` on the template, `isRest` on the row) default to false, so
backups written before this read back exactly as they did.

**The rows got much smaller.** An exercise was a two-line card with two icon
buttons -- eight of them was 700pt of scrolling. It is one 56pt row now: drag
handle, name, and the prescription ("3 x 10 · 60kg · 1:30") on the right. Edit
and delete moved onto the swipe gestures.

**Swipe-to-edit, app-wide.** `SwipeActionRow` now takes an `onEdit`: swipe from
the leading edge to edit (blue), from the trailing edge to delete (red). Wired
into every list -- meals, both template screens, the food catalog, the exercise
library, sleep and the template editor.

Also fixed a duplicated sheet drag handle: the theme sets `showDragHandle:
true` and `AppSheet` drew its own on top, so every sheet in the app had two.

### The iOS shell, actually looked at (2026-08-09)

Shipped the conversion below with a green suite and a clean analyzer, and it
was badly broken on a phone. Reported as "the UI looks broken in a lot of
areas", which was generous -- the meals and workouts home screens rendered
*nothing at all*.

- **`ISSUES.md` #87**: `ShortcutRow` stretched a `Row` against the unbounded
  height a sliver hands down, which throws in `performLayout` and fails the
  whole subtree. One bad row, two entirely blank screens.
- **`ISSUES.md` #88**: `cupertino_icons` was never a dependency, so every
  `CupertinoIcons` glyph in the new UI -- every "+", chevron, ellipsis and
  checkmark -- was a tofu box.
- **`ISSUES.md` #89**: five pre-existing horizontal overflows, worst 184pt.
- Two cosmetic ones: the date strip's label was 30pt left of centre (the Today
  slot was only reserved on one side), and "Track your nutrition for2026-08-09"
  lost its space (the ARB's trailing space does not survive codegen).

**The lesson is the test, not the fixes.** `test/widget/page_smoke_test.dart`
now renders all 22 screens at 402x874 and fails on any layout exception. Every
bug above is invisible to `flutter analyze` and to unit tests of the widgets
underneath; #87 reproduces in that file the moment the fix is reverted. Nothing
in the suite had ever pumped a whole page.

### One iOS shell for every screen; workouts realigned with meals (2026-08-09)

Asked for as "make the workout page like the meals page, workout templates like
the meal templates, exercises like food -- and make the view iPhone style
100%". Two jobs: the areas had drifted into different shapes, and the whole app
was wearing Material chrome on an iPhone.

**The kit** (`lib/core/ios/`) is the part that matters -- every screen is now
built from it rather than assembling its own `Scaffold` + `AppBar`:

| File | What it gives every screen |
|---|---|
| `app_scaffold.dart` | `AppScaffold` (collapsing large title, chevron back, nav-bar actions, pinned header, bottom bar) and `AppNavScaffold` for screens whose body is not a scroll view |
| `sheets.dart` | `showAppActionSheet`, `showAppConfirm`, `AppFormPage` + `pushModalPage` |
| `swipe_row.dart` | swipe-to-delete, long-press actions, the ellipsis row button |
| `inset_list.dart` | iOS inset-grouped sections and rows |
| `controls.dart` | sliding segmented control, search field, filter pills, filter banner |
| `date_strip.dart`, `shortcuts.dart` | the day picker and the shortcut tiles the meals/workouts home screens share |

Material widgets underneath, so `theme.dart`'s eight themes, the per-area
meals/workouts/sleep colours and the custom colour picker all keep working
unchanged; nothing in the theme layer was touched.

**What actually moved.** The workouts home screen was an undated list of every
template stacked above the last five sessions; the meals home screen was a day
view. They are the same screen now -- pick a day, see the day's totals, see the
entries, add another -- which needed a new `watchSessionsByDate` on the sessions
repository. Workout templates moved to `/workouts/templates`, mirroring meal
templates, so the workout routes are now the same shape as the meal routes
(`templates` = list, `templates/new` and `templates/:id` = editor). The exercise
library gained the search and filtering the food catalog already had; at 115
exercises it needed them.

**Chrome, everywhere.** Seven floating action buttons became navigation-bar "+"
buttons (keeping their widget keys, so the flow tests still address them).
Every `PopupMenuButton` became an iOS action sheet, reachable from an ellipsis
button *and* a long press, with swipe-to-delete alongside. Every delete
confirmation became one `showAppConfirm`. The food and exercise editors were
centred dialogs capped at 85% of the screen and scrolled internally -- they are
full-screen modal pages now. The theme, language and profile pickers became
inset-grouped lists. The secondary destinations of an area (catalog, templates,
settings) are labelled shortcut tiles rather than unlabelled glyphs crowded
into the bar -- the workouts page had already been forced to drop two of them
because the title wrapped on a 393pt screen.

Two bugs fell out of reading every title and destination out loud: `ISSUES.md`
#85 (the meal editor titled itself "Add Food") and #86 (a Settings row labelled
"Workout Templates" opened Workout Settings).

Fast suite green at 997. `flutter analyze` clean. The device suite's finders
were updated for the new chrome but have **not** been run -- that needs a
booted simulator.

### Fast-food macros corrected against the Israeli menu (2026-08-09)

`ISSUES.md` #83, closing the owner-action flagged in #79. Read from McDonald's
Israel's own nutrition calculator rather than an aggregator — the first two
attempts were both wrong, which is the point worth recording: a plain search
returned US values presented as Israeli, and two Israeli aggregator sites
disagreed with each other, one of them impossibly (99 kcal/100g for a Big Mac
against its own stated serving total). Neither was used. The official
calculator is JavaScript behind an iframe, so it needed a real browser. Every
figure taken from it reconciles against 4/4/9 within 2% — that check is what
made it trustworthy.

| | was (US) | is (Israel) |
|---|---|---|
| Big Mac | 590 kcal, 34g fat | **434 kcal, 18.8g fat** |
| McChicken | 400 | 340 |
| Cheeseburger | 300 | 276 |
| Hamburger | 250 | 227 |
| Fries | 320 | 294 |
| McFlurry Oreo | 510 | 445 |
| Coca-Cola | 210 | 169 |

The menu differs in *what exists*, too. Israel has no Quarter Pounder (it has
the larger Mac Royal), no Filet-O-Fish (only the Double Mac Fish) and no
6-piece nuggets. Those rows keep their US numbers and now say **"McDonald's US
menu"**, with the three Israeli items added alongside under new ids — an id is
permanent and a logged meal points at it, so correcting a number is right but
changing what a row *is* would rewrite history.

Also cleared the mechanical half of ROADMAP C5: 17 hardcoded strings that
already had an l10n key are now wired. Two traps were caught by checking rather
than trusting the value match — `onboardingInjuriesBack` is the body part
("גב"), not the navigation "Back" ("חזור"), which would have put *torso* on
five back buttons; and one "Sleep" was a stored event title, not a label.

**Newly found and left open:** `profile_page.dart` has *zero* localisation —
the whole screen, not the few strays C5 described. Tracked as `ISSUES.md` #84.

### Exercise library: 58 → 115, and rehab that actually fills a session (2026-08-09)

Measured before touching anything, and the gaps were concrete.

**Rehab was the reported problem, and there were two.**

`SetupEngineService.getRehabExercises` was dead code with **no production
callers** — a hardcoded map of exercise *name strings*, covering three of the
seven body parts, sitting next to the real implementation. Its own test even
asserted that an elbow injury returns nothing, as if that were correct.
Deleted, the same way `getMacroPercentages` was.

The real path — `rehabFor` tags filtered by the user's equipment — worked but
could not fill a session. `WorkoutTemplateGenerator` asks for five exercises
and **silently skips the session** when the pool is empty. Measured pool with
no equipment: shoulder 2, elbow 2, knee 3, ankle 3. So a shoulder-injured user
with no bands got a two-exercise physiotherapy session, and an ankle-injured
one could not reach five *however well equipped*. Every body part now reaches
five with nothing but bodyweight — verified end to end through the generator,
not just by counting rows.

**Training coverage had holes you could not work around.**

| | bodyweight-only, before | after |
|---|---|---|
| Hamstrings | **0** | 3 |
| Shoulders | **0** | 2 |
| Biceps | **0** | 2 |
| Calves | 1 | 2 |
| `carry` pattern | **0 exercises, any kit** | 2 |

A user who owned nothing simply could not train hamstrings, shoulders or
biceps, and no generated plan could ever contain a carry.

**57 exercises added**, filling every measured gap: Nordic curls and
glute-ham walkouts, pike push-ups and wall handstands, chin-ups and towel
curls, reverse and Bulgarian lunges, hip thrusts, farmer and suitcase carries,
jump rope and burpees, and 17 rehab movements chosen so each joint has five
equipment-free options.

**The base, as with the food catalog:** the library moved into
`lib/data/catalog/starter_exercises.dart`, every row got a Hebrew name and
muscle label, and `exercise_audit_test.dart` now enforces the *coverage*
invariants rather than just field validity — because a library where every row
is perfectly tagged can still be unable to program a session, which is exactly
what this one was.

Two things the audit caught while being written:

* **Nothing may both rehabilitate and endanger the same body part.** Such a row
  would be put into a physiotherapy session for the exact injury it aggravates.
* **An injury must not silently wipe out a muscle group.** One case is real
  rather than a gap and is now pinned by name: every way to train the triceps
  loads the elbow extensors, so an elbow injury correctly leaves no direct
  triceps work. Any *other* pair joining that list is a coverage hole and the
  test will say which.

**The migration bug was here too.** `_applySnapshot` replaces the exercise list,
so all 57 additions would have reached nobody who already had the app —
identical to the food catalog. Rather than copy that fix, the high-water mark
is now one generic implementation (`_mergeNewSeededRows`) shared by both; the
contract is subtle enough that two copies would drift. Hebrew names are
backfilled onto existing rows too, and a renamed row keeps its own name while
still getting its movement tags — renaming changes what a row *is*, not how it
loads the body.

### Catalog: 233 foods, and a real category axis (2026-08-09)

**109 → 233 foods**, and categories are now a field rather than comment
headers in a source file, so the app can actually group and filter by them.

*Categorisation.* `FoodCategory` is a stored, bilingual, persisted field on
every food — 14 categories in a deliberate display order (protein, dairy,
grains, legumes, vegetables, fruit, nuts & seeds, fats & oils, sauces & spreads,
drinks, snacks & sweets, prepared dishes, supplements, fast food) plus `other`
for user-added foods, which the shipped catalog is forbidden to use.

It is a **separate axis from `FoodTag`**, on purpose. Tags answer "what does
this contain" and drive diet/allergen filtering; a category answers "where
would I look for this in a shop". Broccoli has no tags at all and still needs
to be findable under vegetables. `israeli` is a third, narrower axis — cuisine,
not category — so shakshuka is a prepared dish *and* Israeli without one fact
displacing the other. 39 items now carry it.

*The catalog page got usable.* It had no search box and no grouping, which was
survivable at 53 foods and absurd at 233. It now has a search field (matching
both names, either language) and a row of category chips that only offers
categories with something in them — a vegan is not shown an empty Fast Food tab.

*What was added (123 rows):*

| | |
|---|---|
| Protein | ground turkey, sardines, tilapia, cod, sea bass, lamb, liver, deli slices, hot dog, whole chicken, wings, tuna in oil |
| Dairy | whole/skim milk, plain yogurt, mozzarella, parmesan, cream cheese, sour cream, heavy cream, kefir |
| Grains | white bread, white pasta, bagel, tortilla, corn flakes, granola, rice cakes, bulgur, barley, matza, challah, instant noodles |
| Vegetables | lettuce, cabbage, green beans, beetroot, garlic, celery, pumpkin, asparagus, brussels sprouts, okra, leek, radish, butternut |
| Fruit | pear, peach, mango, pineapple, kiwi, melon, cherries, pomegranate, clementine, persimmon, fig, raisins, dried apricots |
| Drinks | water, coffee, tea, juices, cola, diet cola, sports/energy drinks, coconut water, almond & oat milk, beer, wine, vodka |
| Sauces | ketchup, mustard, soy sauce, sugar, jam, chocolate spread, maple syrup, BBQ, mayonnaise, almond butter, zhug, amba |
| Snacks | dark/milk chocolate, cookies, crisps, Bamba, Bisli, popcorn, pretzels, croissant, sufganiyah, rugelach, ice cream |
| Prepared | pizza, homemade burger, sushi, caesar salad, lentil soup, omelette, tuna sandwich |
| Legumes / nuts | kidney & white beans, green peas, ful, split peas, pistachios, pecans, hazelnuts, pine nuts, sesame, flax, coconut |

*Two fixes to the audit itself, found while extending it:*

* **The energy check was vacuous for per-ml and per-gram foods.** The absolute
  tolerance was a flat 15 kcal, but every value on a per-ml row is around 0.5 —
  a milk row with **ten times** the correct fat passed. The tolerance is now
  stated per 100g of serving basis and scaled by unit.
* **Alcohol needed an honest exemption.** Ethanol is 7 kcal/g and is not
  protein, carbohydrate or fat, so a beer's calories genuinely cannot be
  reconstructed from its macros. `containsAlcohol` exempts a row from the
  energy identity and nothing else — and the audit fails a row that sets the
  flag without needing it, so it cannot be used to wave anything through.

Every new row was validated against the audit rules before being written, and
all 233 pass. The audit also now enforces that no shipped food is left
unclassified, that a food sits in the block its category names, that both
language labels exist, and that the basics a first-week user logs are present.

Upgrading installs get categories backfilled onto rows they already had, with
the same rules as the Hebrew-name backfill: field-level, never overwriting a
user's value, never resurrecting a deleted food, and skipping a row the user
renamed — a repurposed "Chicken Breast" does not get told it is protein.

### Why the carbs goal was unreachable (2026-08-09)

Reported as "it's really hard to get to the carbs goal". Measured rather than
guessed at, and it turned out to be a real bug in the meal generator plus one
piece of arithmetic worth understanding.

**The bug.** `MealPortionSolver` capped every per-100g food at 400g and every
countable food at 4 units, regardless of what the food was doing in the meal.
At normal-to-high calorie targets that cap binds on the starch first, and a
generated day for an 80 kg bulking profile came out:

| | target | plan | |
|---|---|---|---|
| kcal | 3030 | 2594 | −14% |
| protein | 160g | 173g | +9% |
| **carbs** | **409g** | **256g** | **−37%** |
| fat | 84g | 102g | +22% |

Every carb source was pinned at its ceiling — rice 400g, sweet potato 400g,
bread 4 slices — so the solver closed the remaining calorie gap with the only
slot that had headroom left, which was fat. The plan read as "short on
everything except fat", and no amount of following it could reach the carb
target.

Bounds are now role-aware: the starch slot gets a 600g ceiling, but **only when
the food is actually dilute** (≤150 kcal/100g). Role alone is not enough — oats
are a carb source at 389 kcal/100g, and 600g of dry oats is 2,300 kcal, which
is not a portion. What makes a big plate of rice reasonable is that it is
mostly water, and energy density is already in the data. Same profile now:

| | target | plan | |
|---|---|---|---|
| kcal | 3030 | 2984 | −2% |
| protein | 160g | 168g | +5% |
| **carbs** | **409g** | **367g** | **−10%** |
| fat | 84g | 98g | +18% |

Across the seven profile shapes in the quality test, worst-case calorie error
went from 17.1% to 3.9% and worst-case carb undershoot from −36% to −2%.
Nothing regressed: protein and fat are equal or slightly better everywhere.

**Why the tolerance hid it.** The quality test allowed carbs to be off by ±42%
and calories by ±22%. Both are now set just outside measured worst case (38% /
8%), because the solver is deterministic and slack "just in case" is what let a
37% miss pass as normal. `Portion` now carries its `PortionRole` so the bound
contract can be checked rather than restated as a magic number.

**The arithmetic, which is not a bug.** Carbs are the residual: protein comes
from body weight, fat takes a fixed share of calories, and carbohydrate is
whatever is left. That makes it the largest number and the one that absorbs all
the slack — at maintenance for an 80 kg male it is 353g, 51% of intake. It also
means the four numbers are not independent. **If you hit calories and protein
and fat, you have hit carbs**; missing carbs specifically means either coming
in under on total calories, or going over on fat. Fat is the easy one to
overshoot, since 20g of it — a splash of oil — is 180 kcal, which is 45g of
carbohydrate off the budget.

### The food catalog: audited, doubled, bilingual (2026-08-09)

**53 foods to 109**, every one of them checked as data rather than trusted.

*The base, built first:*

* The catalog moved out of a method body in the middle of `drift_database.dart`
  and into `lib/data/catalog/starter_foods.dart`, where it is a table with its
  sources written down.
* `FoodMacroAudit` checks a food's numbers against physics and arithmetic:
  energy agrees with 4/4/9 within a fibre-aware tolerance, nothing is negative,
  and a per-100g food cannot contain more than 100g of macros or beat pure fat
  for energy density. `catalog_audit_test.dart` runs it over every row, plus
  unique ids, valid units, tag consistency (dairy implies animal-origin;
  shellfish implies fish) and Hebrew coverage. **Adding a food means passing all
  of it.** It caught two real tagging bugs in the new rows while they were being
  written.
* The audit of the existing 53 found no wrong numbers. The apparent outliers —
  broccoli at 34 kcal against an Atwater 43 — are fibre and USDA's
  food-specific energy factors, correct as published, and the tolerance is
  shaped around that rather than around tidiness.

*Reaching people who already have the app:*

`_applySnapshot` **replaces** the seeded catalog rather than merging it, which
is right (merging would duplicate all 53 foods every boot and resurrect deleted
ones) but meant a catalog addition only ever reached fresh installs. Fifty-six
new foods nobody could see is not a shipped feature. `AppDatabase` now keeps a
high-water mark of starter ids it has *offered* — a different thing from the
ids it holds — so a new food arrives exactly once and a deleted one stays
deleted. Ids 1–53 are recorded as a frozen legacy set, which is what lets an
upgrading snapshot with no record of its own history be read correctly. The
mark travels in the backup too, so a restore cannot resurrect anything either.

*What was added:*

| Group | Count | Notes |
|---|---|---|
| Israeli | 26 | hummus, tahini (raw and prepared), falafel, pita/laffa, shakshuka, schnitzel, shawarma, sabich, couscous, ptitim, bourekas, malawach, jachnun, the dairy shelf by fat percentage, halva, medjool dates, olives |
| Protein supplements | 7 | whey isolate/concentrate, casein, plant, mass gainer, bar, RTD shake |
| McDonald's | 11 | Big Mac through McFlurry, each branded so it is never mistaken for a generic food |
| Everyday staples | 12 | the audit found no potato, no onion, no chicken thigh, no steak — all things a user logs in week one |

`scoop` is a new serving unit: protein powder is sold and measured that way,
and converting to grams would invent precision the tub does not have.

*Hebrew:* every one of the 109 rows now has `nameHe`. The bilingual plumbing
already existed and was waiting on content; the Israeli foods made it
unavoidable, since they have no natural English name. Food search now matches
**both** names in either language mode — it previously matched English only, so
adding Hebrew content without this would have made half the catalog
undiscoverable to the people it was added for.

*Caveat worth repeating from the source:* branded fast-food values are the
chain's published US figures, and menus differ by country. Israeli McDonald's
is not US McDonald's. They are close, not exact, and a user can edit any row.

### Nutrition targets were not a coherent plan (2026-08-09)

The per-food macro math (`FoodNutritionMath`) checked out — the problem was the
engine that produces the daily targets those numbers are measured against.
`SetupEngineService` had four separate defects:

* **Fat was never a target.** `calculateFatTarget` returned the 0.6 g/kg
  essential-fat *minimum* and ignored its own `calorieTarget` and `proteinG`
  parameters entirely. Fat landed at 13–16% of intake and every calorie it did
  not claim was dumped into carbs — an 80 kg maintenance profile got 48 g fat
  and ~370 g carbs. Fat is now a share of the calorie budget (25–30% by goal),
  floored at the essential minimum.
* **A flat ±kcal adjustment.** `-400` for fat loss is ~13% for a 3000 kcal
  athlete and ~30% for a 1350 kcal sedentary user. Now 20% down / 10% up,
  capped in absolute terms, and floored at 1200 kcal (women) / 1500 kcal (men)
  — the old formula handed a 50 kg sedentary woman a **922 kcal** target.
* **Protein scaled off total body weight.** 2.2 g/kg at a high BMI prescribed
  264 g/day for a 120 kg user, over half their calories. Now scaled against
  adjusted body weight above BMI 27.5, and capped at 40% of intake.
* **The four numbers did not have to agree.** Carbs silently clamped to 0 when
  protein and fat overran the budget, leaving a target set where 4P + 4C + 9F
  did not reconstruct the calorie target. `calculateTargets` now solves all
  four together, walking fat and then protein back toward their floors instead,
  and rounds so the grams still reconcile.

`getMacroPercentages` is gone: dead code that documented splits (fat 25–35%)
the engine never actually produced.

Onboarding and the Profile page's recompute had each open-coded the same four
calls; both now go through the single `calculateTargets`, so which screen you
edit from can no longer change your targets. Generated meal templates improve
for free — `MealTemplateGenerator` sizes every meal against these targets.

Covered by 72 new fast tests in `test/regression/setup_engine_test.dart`,
including a sweep of all 72 profile shapes the onboarding form can produce,
each asserting the target set reconciles and sits in a defensible range.

### Custom foods and exercises could not be saved on a phone (2026-08-07)

`ISSUES.md` #77. Both the add/edit food dialog and the add/edit exercise dialog
were a `Column` with no scroll view. On a 402x874 phone the content overflowed
its dialog by 159pt and pushed the Add / Update button to y=926 — past the
bottom of the render tree, with nothing to scroll. The button was unreachable,
so adding a custom food or exercise was **impossible on a real device**.

Each dialog now caps at 85% of screen height and scrolls only its fields, with
the title and action row pinned.

Found by running the full integration suite rather than by reading the code, and
the reason it had gone unnoticed is worth recording: `tester.tap()` does not
fail when its target is off-screen — it misses, prints a `warnIfMissed`
*warning*, and carries on, so the run died several steps later at something
unrelated and looked like test rot. `integration_test/support/app_launcher.dart`
gained `tapVisible()` (ensureVisible + tap), and every form and onboarding
button now goes through it.

### New: onboarding → full schedule integration flows (2026-08-07)

`integration_test/regression/onboarding_schedule_flow_test.dart` — four flows
that all **start from a user who already has three weeks of history** (meals,
progressive training, sleep, weigh-ins) via a new `seed` hook on the test
harness. An empty install is the easy case; the interesting question is whether
generation copes with, and does not destroy, data already there.

They assert that completing the real wizard leaves: workouts, meals and one
sleep event; every event recurring rather than one-off; every workout pinned to
a template; counts matching the profile just saved; the schedule actually
rendered on the calendar rather than merely stored; the analytics screen
populated; and the pre-existing history intact.

### Analytics: duplicate rows, accessibility, Hebrew (2026-08-07)

Three follow-ups closed together — `ISSUES.md` #75, #73, #72, plus #76 which
only surfaced because of them.

- **#75 — scheduling something for *right now* showed it twice.** The dialog
  wrote the real meal / session / sleep entry *before* constructing the event,
  so the logged row had no `sourceEventId` and the calendar rendered the plan
  and the log side by side: #57's symptom via a new path. The event is now
  built first, `_createDataFromTemplate` takes the id as a **required**
  argument (which is what makes the ordering un-reversible), and
  `createMeal` / `createSession` / `createEntry` finally accept the link at all.
  `metadata.dataId` is merged rather than replacing the map, so a recurring
  event's occurrence history survives an edit.
- **#73 — the charts were silent under VoiceOver.** Every chart is wrapped in a
  `Semantics` node describing what a sighted user reads off the shape: measure,
  bucket, coverage, average, range, direction, goal. Direction is only called a
  trend when the drift covers at least half the series' own spread — that ratio
  is what separates calorie noise from a real body-weight decline, where no
  absolute threshold could.
- **#72 — the screen is bilingual.** 77 new keys in both ARB files; not one
  English literal remains in `lib/features/analytics/ui/`. The insight rules
  still emit numbers rather than sentences, so all eight translate as ARB keys.
  The Hebrew is not a translator's — #31 still covers that pass.
- **#76 — every multi-placeholder ARB string had its arguments in the wrong
  order.** `gen-l10n` orders parameters alphabetically by placeholder name
  absent metadata, and no existing key had ever hit it. `"Average {average},
  from {min} to {max}"` generated `(average, max, min)`, announcing the range
  backwards. Seven keys were affected, silently. Metadata is now declared for
  all 33 parameterised keys.

581 → 606 fast tests.

### A scheduled event could save without ever appearing (2026-08-07)

`ISSUES.md` #74. Anything scheduled into a month the user had *scrolled to* was
written to storage correctly and never rendered.

`CalendarNotifier.refresh()` reloaded one month — `state.focusedDate`. But
`onMonthChanged` deliberately never moves `focusedDate` (moving it re-animates
the scroll list, which was #44), so it stays on whichever month the page opened
at however far you scroll. Now the notifier tracks the months actually paged in
and refreshes all of them, plus the month of the event being acted on — so
scheduling into a month never yet visited works too. Two hand-rolled reloads in
`calendar_page.dart` that had been working around this for the complete and
delete paths were removed.

The regression test asserts against `CalendarState.days`, not the service: the
service was already correct in every case, so a service-level test would have
stayed green through the whole bug.

### Analytics screen (2026-08-07)

A dated view of everything logged, at `/analytics` (dashboard header, not the
bottom bar — five destinations already wrap their labels at 393pt). Planned in
`docs/archive/ANALYTICS_PLAN.md`.

- **Goals-together hero chart.** One bar per bucket, split into equal segments
  for calories / protein / training / sleep. A full-height bar means the whole
  day was hit, which reads without a legend. Streak and best streak above it,
  today's rings below.
- **Calorie scoring follows the profile goal.** `fat_loss` counts comfortably
  under target as a win (with a floor, so starving still fails), `muscle_gain`
  wants the target met or beaten, everything else is a ±10% band. A flat band
  for everyone marks a cutting user's best day as a failure.
- **Rest days count once the week's target is met**, so a perfect week is
  possible for someone who does not train daily.
- **Strength: estimated 1RM, not raw load.** Adding a rep at the same weight is
  progress and a raw-weight line hides it — the exact false "I'm stuck" reading
  the plateau strip is supposed to be the only source of.
- **Plateau strip** covers every loaded exercise at once, worst stall first:
  last working weight, sessions at it, days since it moved. Fires only at ≥3
  sessions *and* ≥14 days; a deload does not reset the clock, and bodyweight
  exercises are never flagged.
- **Body-weight history** is a new tracked entity (`BodyWeightEntryData`),
  upserted per calendar day. Charted as a 7-ish-day EMA with the raw weigh-ins
  as dots — daily weight moves a kilo on water alone. In the backup from the
  same commit that introduced it (export `1.4.0`).
- **Insight rules** — plateau, PR, protein shortfall, calorie drift, volume
  drop, sleep debt, consistency win, neglected muscle. Pure functions over the
  computed view, capped at three cards, emitting numbers rather than strings so
  wording stays in one place.
- **Charts are hand-painted**, no charting dependency: four `CustomPainter`
  primitives that read the app's 9 themes and custom section colours directly.
- **One provider, one pass.** Every section reads a slice of a single
  `AnalyticsView`; nothing queries per-card. Sleep goal added to preferences
  (default 8h); in-progress sessions are excluded from every aggregate.
- 531 → 581 fast tests.

### Goal-driven workout programming (2026-08-06)

Generated workouts were `3 sets x 10 reps, no weight, no rest` for every goal
and every person -- a placeholder that looked like a program. Filed as
`ISSUES.md` #70.

- **Sessions are programmed from the goal.** Sets, reps and rest now come from
  the goal (`muscle_gain` 4x8, `fat_loss` 3x14, `maintenance` 3x10,
  `mobility_rehab` 2x12), with rest split by mechanic -- compounds rest two to
  three times as long as accessories.
- **Exercise count is derived from a time budget**, not fixed. Sessions target
  45 minutes and are capped at 60, warm-up ramps included. A fixed six
  exercises is ~45 minutes at 3x10 and ~75 at 4x8 once real compound rest is
  counted.
- **Starting weights are prescribed**, from bodyweight-relative strength
  standards adjusted for sex, training experience and age, converted to the
  rep range via Epley and rounded to 2.5kg. Only ever for `kg`-based
  exercises; bodyweight, band and timed work get none.
- **New onboarding question: training experience.** Activity level is a
  calorie input and a poor strength proxy -- an active postman is not an
  experienced lifter.
- **Splits target training each muscle twice a week** and support 1-7 days.
  The schedule capped at 5, so asking for 6 silently gave 5; the training-days
  slider capped at 6.
- **Selection is by movement pattern, not muscle name.** Fixes sessions that
  paired Bench Press with Push-ups, or Squats with Bodyweight Squat, while
  never reaching the arms at all. Loaded lifts are preferred over bodyweight
  ones when the user owns the kit, because the progression rule is "add
  2.5kg".
- **Per-exercise rest drives the in-session timer**, replacing one global 90s
  value used for heavy squats and cable curls alike. Visible and editable in
  the template editor.
- **The profile and every setting are now in the backup.** They were in no
  backup at all: restoring on a new phone brought back the meals and workouts
  and dropped the goal, targets, equipment and injuries that give them
  meaning. Preferences are captured by walking the store, so a new setting
  cannot be forgotten.
- Generated templates carry Hebrew names, which `WorkoutTemplateData` has
  supported all along and the generator never filled.

### Notification audit (2026-08-05)

Full pass over the notification path. Dispatch was already fixed (#4/#58/#59);
these are the defects underneath it, in the layer that decides whether the
handler is reached at all. Filed as `ISSUES.md` #69.

- **Snooze and meal "Remove" now actually work.** iOS routes an action to the
  background isolate unless it is declared `foreground` — regardless of whether
  the app is running. All four such actions were missing it, so their handler
  code was unreachable in production. Pressing them did nothing, always.
- **A completed rest timer no longer kills every notification button.** A
  duplicate `NotificationService` in `lib/core/notifications.dart` ran its own
  `initialize()` on the same (singleton) plugin, nulling the tap handler for the
  rest of the session. File deleted; the rest-timer notification moved onto the
  real service.
- **The rest timer plays an actual sound.** It set a volume on a player that
  had no audio source, so the sound switch and volume slider in workout settings
  were inaudible no-ops. Ships a generated beep asset.
- **Notification settings now apply to reminders already scheduled.** Sound,
  vibration, lead time, quiet hours and the category switches were read only when
  an event was written, so toggling one left the existing queue untouched. Every
  such change now re-issues the queue.
- **The queue is re-synced on app start and on language change** — it previously
  drifted after a reboot or timezone change, and pending reminders kept whatever
  language they were scheduled in.
- **The sleep goal-reached alert no longer offers "Start Sleep" / "Snooze 30m"**
  on an alert announcing that the sleep just finished.
- **The rest-timer notification is localized** (it was the last hardcoded English
  user-facing string) and honours the sound/vibration preferences.

### Edit-path fixes (2026-08-05)

- **Calendar "Edit" no longer opens a blank form — or creates a duplicate.** The
  scheduling dialog always supported editing; the Edit action just never handed it
  the event, so the form came up empty *and* saving added a second event instead of
  updating the one being edited. Recurring occurrences now resolve to their base
  event first (editing an occurrence edits the series).
- **Editing a meal, workout or sleep entry no longer un-links it from the calendar
  event that created it.** `sourceEventId` lives only on the DB row, so every
  repository update silently nulled it and brought back the duplicated-row bug.
  Reachable just by stopping a sleep timer started from an event.
- **Editing a meal no longer moves it on the calendar.** Its `createdAt` was being
  stamped forward on every edit, and the calendar falls back to `createdAt` when no
  explicit time is set.
- **Deleted workout sessions and sleep entries no longer resolve by id.** Both
  deletes skipped their `*ById` cache — same class of bug as the referential-integrity
  pass, missed there.
- **Export share sheet no longer crashes on iPad**, which the app ships for: UIKit
  needs a `sharePositionOrigin` to anchor the popover.

- Profile screen wired up end-to-end: view/edit body, goal, activity, targets;
  reachable from Settings and the dashboard. Recomputes BMR/TDEE/targets live
  via `SetupEngineService`, matches `PROFILE_AND_SETTINGS_PLAN.md`'s Option A
  (that plan is now retired — fully superseded by this).
- Calendar events + meal templates added to export/import (was DB-only before;
  scheduled events lived in SharedPreferences and were silently excluded).
- Export gained a real share sheet; import gained a file picker (previously
  paste-JSON-into-a-TextField only).
- Sleep streaks (consecutive nights meeting the sleep goal) added, surfaced on
  the Sleep page.
- Fixed a real DST bug in `AppDateUtils.startOfWeek`/`endOfWeek` — used
  `Duration`-based day arithmetic, which drifts across a clock change; now
  uses the DST-safe `DateTime(y, m, d±n)` pattern already used elsewhere.
- Added `Meal.loggedAt` — a real time-of-day field instead of guessing from
  `createdAt`/keyword matching. Meal editor has a Time (optional) field; the
  calendar prefers it when present.
- "Stop Sleep" affordance surfaced on the dashboard quick-action (reflects an
  active session instead of always reading "Sleep Timer").
- Added a "Delete data older than X" option (Settings → Data Management) for
  meals/workouts/sleep entries and one-off calendar events.
- Fixed 3 real WCAG AA contrast failures in the built-in theme palette (ocean/
  forest/sunset primary colors were 2.5–2.8:1 against white button text,
  below the 4.5:1 bar) — caught by a new `test/regression/theme_contrast_test.dart`
  that audits every built-in theme.
- Added golden tests for `HuePicker`/`SaturationBrightnessPicker` (guards the
  zero-width `CustomPaint` regression class — ISSUES.md #32).
- Added a widget-interaction test tier (`test/widget/`) — tap a widget in
  isolation, assert its callback fired.
- Added `test/regression/notification_scheduling_test.dart` — asserts a
  scheduled event reaches the OS pending-notification queue, without waiting
  on real delivery.
- Accessibility: every icon-only `IconButton` now has a `tooltip`.
- Verified (not removed) `BackgroundRefreshService` — trimmed one dead
  `invalidate()` call after tracing it had no watcher, kept the two that do.

## Earlier

### Performance pass

- **Removed 500ms polling.** Every collection (`meals`, `foods`,
  `mealTemplates`, `workouts`, `sleep`) now has a `StreamController` that
  mutators fire on insert/update/delete, instead of a 500ms polling timer.
  ~60–70% CPU-while-idle reduction; updates are now instant instead of
  delayed up to 500ms.
- **O(n) → O(1) lookups.** Added `Map<String, T>` id-caches (`_foodsById`,
  `_mealsById`, `_mealTemplatesById`, `_exercisesById`,
  `_workoutTemplatesById`, `_workoutSessionsById`, `_sleepEntriesById`)
  alongside the existing lists, kept in sync on every mutation. `getById()`
  calls that used to do a linear `firstWhere()` scan are now instant
  regardless of collection size.

(`OPTIMIZATION_PROGRESS.md`'s remaining open items — moved to `docs/ROADMAP.md`
Epic G, since they're still real and hadn't been tracked as roadmap items.)
