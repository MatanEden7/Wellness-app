# UI alignment — what is centered and what is not

Record of the centering pass (2026-12-10) and the floating add button. Check here before
changing alignment, so the app stays consistent.

## The rule

- **Centered:** card titles, summary cards and their numbers, single action buttons,
  empty states, "hero" areas (the current exercise, finish screens).
- **Left as is (leading — right side in Hebrew):** list rows, form rows (Settings,
  onboarding, editors), section headers inside lists, text paragraphs, chips, chart content,
  progress bars (they are full width by nature).

Centering a list or form row on iOS looks broken (labels and values float apart), so those
stay as iOS draws them.

## Floating add button (`Components/FloatingAddMenu.swift`)

A round "+" above the tab bar, on the leading side (over the Home tab — the right side in
Hebrew). It replaces the top toolbar's add buttons.

| Page | Menu |
|---|---|
| Meals | Quick meal · From template — New meal template · New food · New recipe — Meal templates · Recipes · Food catalog |
| Workouts | Quick workout · New template — Workout templates · Exercise library |
| Sleep | Log sleep · Start sleep timer (when none is running) |
| Home (F6, only with `showsHomeEditor` on) | Edit Home · Add card |

The Dashboard keeps its toolbar (Settings, Calendar, Analytics) — those are navigation, not
"add".

## Changed (centered)

| Page | What |
|---|---|
| Dashboard | Nutrition card title; Today's schedule card (title and done/planned counts); calorie-target suggestion card (title, text, buttons) |
| Dashboard / Analytics | Every card title (`ChartCard`, so also the Insights card) |
| Analytics | The stat rows under each chart (averages, latest / change / per week) |
| Workouts | Today / this week summary at the top |
| Calendar | The status legend under the month grid (done ● · missed ■ · skipped — · planned ○) |
| Workout session | Exercise name and muscle centered between the ‹ › buttons |
| Sleep | "Start sleep timer" button |
| Recipe editor (L11) | "Per serving" / "Per 100 grams" nutrition cards (summaries); the name, ingredient and yield rows stay form rows |
| Food picker, quick multi-add | "Choose portions for N foods" bar at the bottom (single action, full width); portions step: the total (kcal + macros) and the "Add N foods" button |
| Meals | "Added N foods · Undo" toast after a multi-add (a capsule centered at the bottom) |
| Food picker, repeat a past meal | "No meals logged in the last 7 days" empty state |

- Dashboard "Today's activity" (Apple Health) and the connect card: centered cards.
- Dashboard water card (W3, behind `ReleaseScope.showsWaterTracking`): centered card —
  title, −1 / count / +1, ml total. Its Settings section is form rows (not centered).
- Food editor "Photograph the nutrition label" (Q5, behind `showsLabelScan`): a form row.
- Dashboard fasting card (Pro F5, behind `proFasting`): centered card — title, ring with
  elapsed time, time left / target reached, end time, one End / Start button, "Details".
  The fasting screen's status block on top is centered; its start form and history are
  form / list rows.
- Analytics body-measurements card (Pro F5, behind `proMeasurements`): a chart card like
  body weight — centered title, site picker, chart, latest / change stats, two buttons.
  The measurements list and editor are list / form rows.

- Dashboard Custom Home (F6, behind `showsHomeEditor` / Pro `proCustomHome`): the
  widgets are **leading-aligned, on purpose** — they copy iOS widgets (icon and title on
  top, value below, all from the leading edge: the right in Hebrew), so they read as
  widgets, not summary cards. The original cards keep their own (centered) design in
  any layout. Rows fill in reading order (right to left in Hebrew). The
  page name, the empty-Home hint and its "+" are centered single actions. Edit mode: a top
  bar with "+" at the leading end and "סיום" at the trailing end; the "−" sits on each
  widget's leading corner (top right in Hebrew). The gallery is a two-column grid of
  widget previews. With the editor off, Home's cards are today's centered cards. Home gets
  the floating "+" only with the editor on: "Edit Home" and "Add widget".

## Not changed (on purpose)

| Page | What | Why |
|---|---|---|
| All lists | Meal, template, workout, history, sleep and calendar rows | list rows |
| Onboarding, Settings, all editors | Form rows, pickers, steppers | form rows |
| Dashboard / Analytics | Insight sentences | multi-line text reads better aligned |
| Dashboard / Meals | Nutrition bars | full-width bars; label and value sit at the two ends |
| Meals | Vitamins & minerals summary row | it is a list row with a chevron |
| Workout session | Completed-set chips, finish-screen set lists | wrapping chips / lists |
| Workout template editor | "Why this plan" lines (generated templates) | text paragraphs in a form |
| Workout session | "Find your weight — start light" hint | centered, part of the current-set hero |
| Workout session | "Swap exercise" button (W-3) | centered under the exercise name in the header card |
| Swap exercise sheet | "Instead of …" header | centered summary; the candidates below are list rows |
| Food picker, quick multi-add | Selection rows (checkmark before the row, so on the right in Hebrew) and the portions step's per-food rows (name, amount field, unit, kcal) | list / form rows |
| Food picker, repeat a past meal | The "Repeat a past meal" entry row and the past-meal rows (name, day, kcal, the foods), grouped by time of day | list rows |
| Food editor, custom foods | "Similar foods already saved" rows, the "label values: per 100 g / per serving" picker, serving size field, and the calories warning / "saved per 100 g" lines in the nutrition footer | form rows / footer text (leading) |
| Food picker, logging speed | "Add to meal" and "Add and keep adding" (full-width single actions, centered); the "N foods added" line atop the list (leading); the ⊕ log button at the end of a favourite row (trailing) | single actions centered / list rows |
| Label photo review | Value rows (name, "check" / "not read" mark under it, value field at the end) and the "Use these values" action (centered) | form rows / single action centered |
| Food picker search | Result rows (highlighted name, "serving · kcal"), the "no matches" section (create / scan or look up the typed barcode / clear search) and the online-search rows | list rows; the "no matches" line is the section header |
| Workout session | "Up next", total volume and personal-best lines | centered, part of the complete / finish cards |
| Workout session | Exercise overview sheet rows | list rows |
| Workout session | Form cue under the exercise name, warm-up hint | centered, part of the header card / current-set hero |
| Workout session | "Your plan adjusted" card, deload-week banner (W-7, Pro) | centered cards under the progress bar |
| Template editor → Plan changes (W-7, Pro) | change rows | list rows |
| Already centered before | Quick-stat cards, sleep summary card, workout set editor, rest timer, finish and empty screens, calendar headers | — |
| Apple Health | Health workout rows (Workouts), Health nights (Sleep) | list rows |
| Settings → What to show (L14) | Area switches, water / vitamins / fasting switches, the last-area reason line | form rows |
| Onboarding goal step (L14) | "What do you want to track?" checkmark rows | form rows (multi-select list) |
| Plan reveal (L14) | "Go to Sleep" action for a sleep-only plan | centered single action, like start workout / log meal |
