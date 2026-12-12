# WellnessX — Feature Summary

What the app does, in one page. iPhone, iOS 18+, English + Hebrew (Hebrew default),
fully offline — all data stays on the device. Snapshot of branch `6`, 2026-12-01.

## 1. Getting started

- **Onboarding** — language → sex, age, height, weight → goal (fat loss / muscle gain / maintenance / rehab) → activity level → training days, experience, equipment → diet type, meals per day (2 / 3 / 4 / IF 16:8), food exclusions (allergens) → injuries.
- **Computed targets** — BMR, TDEE, calories, protein / carbs / fat. Safety gates: no fat-loss plan under 18 or at BMI < 18.5.
- **Auto-generated plan** — meal templates, workout templates and a recurring calendar schedule built from the profile.

## 2. Dashboard (tab)

- Day / week view: today's nutrition vs. target (kcal + macros), workouts, sleep.
- Today's schedule, with "Resume" for an active workout and a banner while sleep tracking runs.
- Latest body weight (tap to log).
- **Insights** — up to 3 observations from the last 4 weeks (plateaus, records, protein shortfall, calorie drift, volume drop, sleep debt, streaks, neglected muscles).
- **Adaptive calorie target** — after ~4 weeks of logging and weighing, offers a target based on what you actually burn (Apply / Later).
- Entry points to **Calendar** and **Analytics**.

## 3. Meals (tab)

- **Log meals** — new, from a template, from favourites, or "Log again today" on any logged meal; meal type (breakfast / lunch / snack / dinner / late snack), date, note.
- **Day / week view** — meals eaten, planned meals, daily totals or 7-day average.
- **Recent foods** — top of the food picker, at the amount you used last time.
- **Food catalog** — 235 bilingual starter foods + custom foods (name, brand, unit, category, serving, kcal, macros, allergen tags); search and filter.
- **Meal templates** — generated or your own; favourite, edit, "use now".
- **Vitamins & minerals** (optional, Settings) — 14 nutrients vs. age/sex goals and upper limits (US DRI); low / on track / perfect / more than needed / over limit; top food sources. Data from USDA FoodData Central.

## 4. Workouts (tab)

- **Today** — scheduled workouts, favourites, active session, weekly training time.
- **Workout session** — exercise by exercise, log reps and weight per set, see last time's set, get a +2.5 kg hint when you hit every rep, edit/delete sets, add exercises mid-workout, swap an exercise for a similar one (same movement, your equipment and injuries; today only or also in the plan), finish summary.
- **Rest timer** — auto-starts after a set, ±15 s, skip; alert with sound when rest is over (also a notification when the app is in the background).
- **Templates** — generated programs or your own: exercises, sets / reps / weight / rest, breaks between exercises, swap an exercise; favourites. Generated days fit the chosen session length and vary between A / B days.
- **Exercise library** — 129 bilingual exercises + custom ones (muscle, equipment, unit, notes).
- **Quick workout** — start an empty session.
- **History & progress** — finished sessions, personal records, estimated 1RM, best set per exercise.

## 5. Sleep (tab)

- Log sleep manually (bedtime, wake time, quality 1–5, notes) or with a **live sleep timer**.
- Last night, 7-night average, goal, recent history.

## 6. Calendar

- Month / week / day views.
- Events: workout, meal or sleep — linked to a template, with date/time, notes and repeat (none / daily / weekly / monthly / custom).
- Mark a day done / not done; edit or delete one day or the whole series.
- A day counts as done automatically when a meal, workout or sleep is logged against it.

## 7. Analytics

- Range: week / month / 6 months / year; insights card on top.
- Charts: nutrition (kcal vs. target, avg macros), training (sets, sessions), sleep (hours vs. goal, quality), body weight (trend, change per week).
- Strength progress per exercise: top set, estimated 1RM, new-record badges.
- VoiceOver descriptions on every chart.

## 8. Settings

- **Profile** — edit all onboarding answers; live target preview; "set my own goals" overrides; delete profile.
- **Notifications** — on/off, meal / workout / sleep reminders, lead time, quiet hours, sleep reminder time, reminder sound; rest timer sound, vibration, default rest time.
- **Dashboard view** — day or week.
- **Vitamins & minerals** — on/off.
- **Appearance** — system / light / dark; accent colour; preset themes (classic, playful, calm); a full custom theme editor for light and dark, with readability warnings.
- **Language** — UI language and content language (switching content regenerates plans, keeps your renames and favourites).
- **Backup & restore** — export everything to a file (unencrypted), import, delete all data.
- **About** — version, build.

## 9. Outside the app

- **Notifications** — reminders per scheduled event, with actions (meal: approve / remove / snooze; workout: start / snooze; sleep: start / stop / snooze); rest-over alert.
- **Widgets** — Today, Next Up, Week, Streak, plus lock-screen widgets.
- **Live Activities** — active workout (exercise, sets, rest countdown) and sleep timer.
- **Siri / Shortcuts** — log body weight, log meal, start workout, start sleep (en + he phrases).
- **Deep links** — `wellness://tab/<tab>`, `wellness://meals/new`, `wellness://calendar`.
- **Background refresh** — keeps notifications and widgets current (~every 12 h).
