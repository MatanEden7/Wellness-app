# Feature briefs — what each feature needs, business-wise

One brief per feature on `docs/ROADMAP.md`: why it is worth building, free or paid, what
it needs (product, data, code, legal, money), how we know it worked, and what can go
wrong. Written 2026-12-12. Reference only; the order of work is the roadmap's.

**Owner:** unmarked = Claude; **me** = needs you.

## FF — feature flags

**FF** = a feature flag in `WellnessServices/ReleaseScope.swift`.

- Every **paid (Pro)** feature has its own FF, named `pro…`.
- `false` = hidden: the free app as shipped. `true` = the paid feature is on.
- Once the subscription exists, a Pro feature shows only when its FF is `true` **and**
  the user has Pro. Before that, `true` simply shows it (for testing).
- Turning a feature off never deletes code, strings or tests.

## The business rules behind every brief

1. **Free must be good enough to beat free Hebrew apps:** logging food, workouts and
   sleep, plans, Apple Health, widgets and reminders stay free.
2. **Pro is decided before v1 ships.** Anything shipped free in v1 stays free (taking it
   away brings one-star reviews). So every Pro candidate is FF `false` at launch.
3. **Best Pro features are ones a new user doesn't miss yet:** features that need weeks
   of data (6-month charts, adaptive target) are invisible on day 1 and valuable on
   day 60, which is exactly when to ask for money.
4. **Each feature has a goal:** *acquire* (more downloads), *activate* (first day works),
   *retain* (still here after 30 days), *earn* (Pro), or *trust* (no lost data, no
   surprises).

## Summary

| # | Feature | Phase | Tier | Goal | Size |
|---|---|---|---|---|---|
| 1 | Quick add | 1 | Free | Activate, retain | S |
| 2 | Copy a day / meal | 1 | Free | Retain | S |
| 3 | Barcode scanning | 1 | Free | Acquire, activate | M |
| 4 | Israeli food catalog | 1 | Free | Activate | M |
| 5 | One reset button | 1 | Free | Trust | S |
| 6 | Feedback button | 1 | Free | Learn | S |
| 7 | Weekly summary | 3 | Free | Retain | S |
| 8 | Shabbat mode | 3 | Free | Acquire (word of mouth), trust | S |
| 9 | Water tracking | 3 · built, hidden · `showsWaterTracking` | Free | Parity | S |
| 10 | iCloud sync | 3 | Free | Trust, retain | M |
| 11 | Opt-in usage stats | 3 | Free | Learn | S |
| 12 | Custom theme editor | v1 hidden → 4 | **Pro** · `proThemeEditor` | Earn | XS |
| 13 | Vitamins & minerals | v1 hidden → 4 | **Pro** · `proMicronutrients` | Earn | XS |
| 14 | Long analytics (6 months, year) | shipped | Free (decided) | Retain | — |
| 15 | Adaptive calorie target | shipped | Free (decided) | Retain | — |
| 16 | Pro subscription (the paywall) | 4 | — | Earn | M |
| 17 | Watch app | 5 | Free (decide) | Retain, differentiate | L |
| 18 | Trainer platform | 5 | Trainer pays | Earn (B2B) | L |
| 19 | Onboarding improvements | 1 | Free | Activate | M |
| 20 | Workout plan improvements | 1 / later | Free (+ Pro progression) | Trust | M |
| 21 | Insights improvements | 1 / 3 | Free (+ Pro deep insights) | Retain | M |
| 23 | Intermittent-fasting timer | built, hidden · `proFasting` | **Pro** | Earn, retain | S |
| 24 | Body measurements + progress photos | built, hidden · `proMeasurements` | **Pro** | Earn, retain | M |
| — | AI photo logging | — | **Dropped** | Not accurate enough | — |

Items 14 and 15 were proposed as Pro and **kept free** (decided 2026-12-12).

---

## 1. Quick add — Free

**Problem.** The catalog has 235 foods; Kaloria claims about 60,000. A user who can't find
what they ate either quits the log or quits the app.
**What it is.** In the food picker and meal editor: "Quick add" → calories (required),
protein / carbs / fat (optional), a short name (optional). Counts in daily totals,
charts and insights like any food.
**Needs.**
- Product: one sheet, two entry points; the item shows as "Quick add" with its name.
- Code: a meal item with no food behind it; totals and analytics accept it; backup
  export/import carries it; Hebrew strings.
- Data: none. Vitamins can't count it — Vitamins (Pro) must say "N items have no
  vitamin data".
**Metric.** Share of meal items that are quick adds. Above ~30% = the catalog is the
problem; it also tells us which names people type most (what to add to the catalog).
**Risk.** Users stop picking real foods → macros less exact. Acceptable: an imperfect
log beats an empty one.

## 2. Copy a day / meal — Free

**Problem.** Most people eat almost the same each day; re-entering it is the top
reason calorie apps get abandoned.
**What it is.** "Log again today" already exists for one meal. Add: copy a whole day to
another date, and copy a meal to any date (not only today).
**Needs.** Day-header menu action and a date picker; reuses the meal-logging store;
copies keep their own ids (editing the copy never edits the original).
**Metric.** Meals logged per active user per week; day-7 retention before / after.
**Risk.** Copying planned (not eaten) meals by mistake — copy only logged meals.

## 3. Barcode scanning — Free

**Problem.** Every Hebrew calorie competitor has it; "ברקוד" is a store search word.
**What it is.** Epic Q in the roadmap: scan in Add Food → own foods first → Open Food
Facts → editor prefilled or empty; the barcode is saved so the next scan is instant.
**Needs.**
- Code: schema V3 (barcode field), Open Food Facts client, VisionKit scanner.
- Legal: **the first network call in the app.** Nothing personal is sent (only the
  barcode), so the privacy label stays "data not collected", but the privacy policy
  and the "everything stays on your device" store text must mention the lookup.
- Permission: camera usage text in Hebrew.
- Money: free (Open Food Facts). GS1 Israel would be fuller but likely paid (**me** to ask).
**Metric.** Scan → found rate. Under ~40% found in Israel means users hit "not found"
often; then the label-photo follow-up (Q5) moves up.
**Risk.** Partial Israeli coverage. Mitigation: hand entry is fast and saved for next time.
**Decisions (me).** Online result opens the editor first (proposed) or saves directly.
**Label photo (Q5, 2026-12-13).** Built and hidden behind FF `ReleaseScope.showsLabelScan`:
after "not found" / offline, "photograph the nutrition label" reads the table on the
device (Vision, no network) into the editor per 100 g. **Risk:** Apple's on-device text
reading lists no Hebrew (checked on macOS; check on an iPhone, **me**), so a Hebrew-only
label can read nothing — the editor then says so and the user types. English/bilingual
labels read fully.

## 4. Israeli food catalog — Free

**Problem.** The starter foods are generic; Israelis eat hummus, shakshuka, ptitim,
Bamba, cottage 5%, pita.
**What it is.** Grow the bundled Hebrew catalog with the most-eaten Israeli foods and
dishes, with serving sizes Israelis use (a pita, a tablespoon of tahini).
**Needs.**
- Data: Tzameret (Ministry of Health food composition database) — **check the licence
  before using it (me)**. Fallback: USDA values for generic foods, product labels for
  brands.
- Code: the existing catalog JSON + tests (every food tagged for allergens and diets).
- Effort: data cleaning is most of the work, not code.
**Metric.** Quick-add share goes down; search "no results" goes down.
**Risk.** Licence terms; nutrition values that are wrong damage trust — verify per food.

## 5. One reset button — Free

**Problem.** Settings has "Delete Profile" and "Delete All Data" (FR-E). Two scary
buttons with unclear differences = accidental data loss or support emails.
**What it is.** One "Delete all my data" under Backup, with a clear warning and an
offer to export first.
**Needs.** Your wording (**me**); the Hebrew text; App Review likes a clear delete.
**Metric.** None needed — it removes a risk.

## 6. Feedback button — Free

**Problem.** Without analytics, users' words are the main data.
**What it is.** Settings → "Send feedback": opens Mail with app version, iOS version and
device model filled in (no health data).
**Needs.** The contact email from `LegalInfo` (**me**); Hebrew strings; a fallback when
Mail isn't set up (copy the address).
**Metric.** Feedback per week; how many requests repeat.

## 7. Weekly summary — Free

**Problem.** Apps are forgotten in week 2. A good weekly message brings people back.
**What it is.** A local notification on Saturday night (after Shabbat — see 8) or
Sunday morning: "This week: 4 workouts, 1,850 kcal a day, weight −0.3 kg." Tapping it
opens a one-screen summary.
**Needs.** Built from the existing insights and analytics; scheduled by the notification
system; on/off in Notification settings; no network.
**Metric.** Notification open rate; week-2 and week-4 retention vs. before.
**Risk.** Feels like nagging when the week went badly — keep the tone positive and
skip weeks with almost no logs.

## 8. Shabbat mode — Free

**Problem.** A large religious and traditional public in Israel doesn't want reminders
on Shabbat; competitors ignore it.
**What it is.** Settings → "Shabbat mode": no reminders from Friday afternoon to
Saturday night.
**Needs.**
- v1: user-set times (e.g. Friday 16:00 → Saturday 20:00). Today's quiet hours are a
  daily window only, so this needs a weekday-aware window in the notification
  preferences and scheduler.
- v2 (optional): times by city from sunset, calculated on the phone (no network).
- Hebrew copy that reads naturally to religious users (**me** to check).
- Holidays (Yom Tov) are a later question.
**Metric.** How many turn it on; mention it in the store text and posts — it is a
marketing line ("the first fitness app that keeps Shabbat").
**Risk.** Getting times wrong is worse than not having it — v1 lets the user set them.

## 9. Water tracking — Free

**Problem.** Expected in a calorie app (Kaloria has it); small but noticed when missing.
**What it is.** Glasses per day vs. a goal; one-tap +1 on the dashboard and a widget.
**Needs.** A small daily record, a dashboard tile, Apple Health water write (optional),
backup export/import.
**Metric.** Share of active users logging water.
**Risk.** Clutter on the dashboard — off by default, turn on in Settings.
**Status (2026-12-13).** Built and hidden behind FF `ReleaseScope.showsWaterTracking`
(free feature, plain flag). Schema 4.0.0 (`SDWaterDay`), Dashboard card (−1 / +1), Settings
switch + glass size (250 ml) + goal (8) + "write water to Apple Health", Today widget line,
backup 1.8.0. Flip the flag to ship; the user still switches it on in Settings.

## 10. iCloud sync — Free

**Problem.** A lost or replaced phone loses everything since the last backup — the
worst possible review.
**What it is.** Already built and off (`syncsToICloud`). Data goes to the user's own
iCloud, not to us.
**Needs.** Paid developer account; **ask App Review about guideline 5.1.3(ii)** (health
data in iCloud) before switching on (**me**); privacy policy line; the steps in
`docs/ICLOUD_SYNC.md`.
**Why free, not Pro.** Many apps charge for sync, but losing data costs more in reviews
than sync could earn. Keep it free.
**Metric.** Fewer "lost my data" messages; users on two devices.

## 11. Opt-in usage stats — Free

**Problem.** App Store Connect shows downloads and retention but not which features
people use.
**What it is.** A Settings switch "Share anonymous usage", off by default, with a
privacy-first service (e.g. TelemetryDeck).
**Needs.** Your decision (**me**); privacy label changes to "collected, not linked to
you"; privacy policy update; no health values ever sent, only events like "quick add
used".
**Risk.** Weakens the "nothing leaves your phone" message. Only if App Store data plus
feedback isn't enough.

---

## Pro features (FF `false` in v1) and the two kept free

### 12. Custom theme editor — `proThemeEditor`

**Today.** `AdvancedThemeScreen`: full light/dark color editing. The three preset themes
(classic, playful, calm) and the accent color stay free.
**Why Pro.** Personalization is a classic paid extra; nobody needs it to reach a goal.
**Needs.** FF + hiding the entry in Appearance settings; the paywall later.
**Risk.** Low value on its own — it is a bonus in the Pro bundle, not a reason to pay.

### 13. Vitamins & minerals — `proMicronutrients`

**Today.** 14 nutrients vs. age/sex goals, top food sources, a Settings switch.
**Why Pro.** Deeper health insight for the most engaged users.
**Needs.** FF hides the Settings switch and the Meals entry; the screen must say how many
items have no vitamin data (quick adds, barcode foods).
**Risk.** Incomplete data looks like a deficiency ("low iron") — the coverage note is
required, and the "not medical advice" line stays.

### 14. Long analytics (6 months, year) — **Free (decided 2026-12-12)**

**Today.** Week / month / 6 months / year ranges, all free.
**Decision.** Stays free, all four ranges. (Proposal was: 6 months and year as Pro.)
**Business effect.** A stronger free app against free competitors; the long view keeps
users who have months of data invested. No FF.

### 15. Adaptive calorie target — **Free (decided 2026-12-12)**

**Today.** After ~4 weeks of logging and weighing, offers a target based on what you
actually burn.
**Decision.** Stays free. It is one of the smartest features and a reason to keep
logging past week 4; a good thing to mention in the store text. No FF.

### 16. Pro subscription (the paywall)

**What it is.** One "Pro" subscription that turns on every `pro…` FF for the user.
**Needs.**
- **Me:** osek patur registration, accountant (VAT, Apple income), Paid Apps
  agreement, bank and tax forms, Small Business Program (Apple's cut 15%).
- **Code:** StoreKit 2 products (monthly, yearly), a paywall screen, restore purchases,
  entitlement check combined with each FF, a 7-day free trial on the yearly plan.
- **Apple rules:** price, length and renewal terms on the paywall; links to terms of use
  and privacy policy; easy cancel (Apple handles it).
- **Early users:** anyone who installed before the Pro release gets a gift (e.g. a free
  month or a lower price) via `AppTransaction.originalAppVersion`.
- **Price:** about ₪14.90 / month or ₪79–99 / year (Kaloria: ₪29.90 / ₪99.90).
**Built, hidden (2026-12-13):** FF `proSubscription = false`. `ProStore` (WellnessStores) +
`StoreKitProClient`; paywall, Pro badges on locked entries, Settings → Pro; local test
config `App/WellnessX.storekit` in the scheme. Early-user gift: 30 days for a first download
below build `ReleaseScope.firstPaidAppVersion` (a **build number**, `CFBundleVersion`).
**Metric.** Paywall view → trial start; trial → paid (category median about 40%); first
yearly renewal (category median about 54%).
**Risk.** Asking too early (day 1) annoys; show the paywall only from a locked feature
the user tapped, never as a pop-up on launch.

---

## Later

### 17. Watch app

**Why.** Logging sets from the wrist is a real reason gym-goers choose an app; few Hebrew
apps have a Watch app.
**Needs.** A paired Watch (**me**); iCloud sync first (so it works without the phone);
`HKWorkoutSession` for heart rate; Hebrew on a small screen.
**Tier.** Free keeps the iPhone app strong; a Pro Watch app is possible. Decide at the
time (**me**).

### 18. Trainer platform

**Pricing (decided).** The trainer pays per active trainee, the first one free, in tiers
— `docs/TRAINER_PLATFORM_PLAN.md` §1a.
**Needs.** Supabase, accounts (Sign in with Apple), account deletion, a new privacy
policy (health data on our servers → Israeli data-security rules apply), payments
(Apple in-app purchase unless guideline 3.1 allows a website), support time.
**Gate.** 10 trainer interviews, a no-server pilot with backup files over WhatsApp,
3+ trainers who say they will pay.
**Competitor.** FitIL (free trainer + trainee app). Our edge must be nutrition and sleep
in the same plan, and the Watch.

---

## Core experience — onboarding, workout plans, insights

These three already exist. They decide whether a download becomes a user (onboarding),
whether gym-goers trust the app (workout plans), and whether people come back
(insights). Reviewed against the code 2026-12-12.

### 19. Onboarding — goal: activation

**Business view.** The most important funnel in the app: every extra step or confusing
screen loses people before they see any value. Target: finished in under 2 minutes by
80%+ of people who start, and something logged or started on day 1.

**Today.** Hebrew release: 5 steps + summary (body → goal, activity, days, experience →
equipment → diet, meals, exclusions → injuries → summary). Settings-style forms. The
summary shows BMR and TDEE. The notification permission pops up cold when the user taps
Finish. Apple Health is not offered. After Finish the user lands on the dashboard with
no "here is your plan" moment. Safety gates (no fat loss under 18 or at BMI < 18.5) are in.

**Recommendations.**
| # | Change | Why (business) | Size |
|---|---|---|---|
| O-1 | **Welcome screen**: one line of value ("food, workouts and sleep in one plan") + "everything stays on your phone" | First impression, trust, sets the promise | S |
| O-2 | **Goal first**, body details second | Starting with what the user wants feels personal; numbers feel like a form | S |
| O-3 | **"Fill from Apple Health"** for sex, age, height, weight | Less typing; Health permission asked with a reason gets more yes | S |
| O-4 | **Optional steps say "skip — you can change later"**: equipment, diet, exclusions, injuries keep good defaults | Fewer drop-offs; the rest is asked later as an "improve your plan" card | S |
| O-5 | **Summary in plain Hebrew**: "Your day: 2,100 kcal, 140 g protein" + the week's plan; BMR / TDEE behind "how we calculated" | Jargon confuses; the plan is the reward for finishing | S |
| O-6 | **Reminder soft-ask** before the system prompt: an example reminder and "allow" / "not now" | A cold "no" to Apple's prompt is almost permanent; reminders drive retention | S |
| O-7 | **Plan reveal + first action**: "Today: Workout A — Start" or "Log your first meal" | Gets the first log on day 1, the strongest sign a user will stay | S |
| O-8 | "Not medical advice" line visible on the summary | Legal protection, App Review | XS |

**How to measure without analytics.** Watch 5 people do onboarding on TestFlight (the
cheapest usability test there is); later, opt-in stats (item 11) for completion rate,
Health and reminder opt-in, and "logged on day 1".

### 20. Workout plans — goal: trust

**Business view.** For gym-goers the plan **is** the product. A plan that looks
amateur, repeats itself, or suggests unsafe weights loses them for good and invites bad
reviews. A credible plan is also the bridge to the trainer business.

**Today.** Rule-based generator: 1–6 training days → a split; sets / reps / rest by goal
(muscle 4×8, fat loss 3×14, maintenance 3×10, rehab 2×12); a fixed **45-minute**
session; compound then isolation exercises; equipment and injuries filter the
catalog (115 exercises); starting weights from body weight × experience × sex × age;
"+2.5 kg" hint when every rep is hit. No deloads, no automatic progression of the
template; I found no "swap exercise" action.

**Recommendations.**
| # | Change | Why (business) | Size |
|---|---|---|---|
| W-1 | **Session length choice**: 30 / 45 / 60 minutes (the budget already exists in code) | Busy people are the biggest segment; a 45-min-only plan doesn't fit them | S |
| W-2 | **Safer first session**: beginners see "find your weight — start light" instead of a number on the first session, and the app learns from what they log | A too-heavy suggestion is an injury risk and a liability; trust beats precision | S |
| W-3 | **Swap exercise** in a session and a template (same pattern, available equipment) | Machine taken or exercise disliked → without swap the plan is abandoned | M |
| W-4 | **"Why this plan"** note: split, sets, progression rule in 3 plain lines | Credibility; users stick with what they understand | S |
| W-5 | **Known split names** in Hebrew: full body, upper / lower, push / pull / legs | Gym-goers recognise them; looks professional | XS |
| W-6 | **Programs reviewed by an Israeli certified trainer** | Marketing line ("reviewed by…"), catches mistakes, and the first trainer relationship for the B2B pilot | **me** |
| W-7 | **Smart progression** (built, hidden — FF `proSmartProgression = false`): the plan updates itself from logs — weight steps, deload weeks, "your plan adjusted" note, per-template history | A **new** feature → a fair **Pro** candidate (`proSmartProgression`) | L |

**Metric.** Share who start a first workout within 3 days; session completion rate;
how often templates are edited (many edits = poor fit); swaps per session.

### 21. Insights — goal: retention

**Business view.** Insights are the reason to open the app when nothing is due: "the
app noticed something about me." They work only if they are **right**, **kind** and
**lead to an action**.

**Today.** 8 rules over the last 28 days (plateau, personal best, protein shortfall,
calorie drift, volume drop, sleep debt, streak, neglected muscle); top 3 by priority on
the dashboard and Analytics. Text only; only the plateau message says what to do; no
tap action, no dismiss.

**Found while reviewing — accuracy risk.** A day counts for calories and protein as
soon as **one** meal is logged. Someone who logs only breakfast for a few days gets
"Calories are running low" / "Protein averaged …" — wrong, and discouraging. Fix
before launch: count only days that look complete (e.g. 2+ meals, or ≥ 50% of the
target) or let the user mark a day complete. (`WellnessDomain/Insights.swift`
`calorieDrift`, `proteinShortfall`.)

**Recommendations.**
| # | Change | Why (business) | Size |
|---|---|---|---|
| I-1 | **Fix partial-day counting** (above) | A wrong insight costs more trust than no insight | S |
| I-2 | **One action per insight**: protein low → high-protein foods in the picker; neglected muscle → add an exercise to a template; sleep debt → bedtime reminder; plateau → open the exercise history | Turns a remark into a habit; tap rate is measurable | M |
| I-3 | **"Getting to know you"** for new users: "log 3 more days for your first insight" | New users see nothing for weeks today; a progress goal motivates | S |
| I-4 | **Tone rules**: lead with a positive when there is one; never praise eating far below target; low-intake messages suggest eating enough | Health-app responsibility; avoids harm to users with eating issues; App Review | S |
| I-5 | **Cooldown + dismiss**: the same insight not shown for weeks in a row; "not relevant" hides it | Repeated text becomes noise | S |
| I-6 | **Feed the weekly summary** (item 7) from the same engine | One engine, two retention touchpoints | — |
| I-7 | **Deeper insights** (later): sleep vs. workout performance, protein vs. strength trend, monthly report | **New** → fair **Pro** candidate (`proDeepInsights`) | M |

**Metric.** Insight tap rate; actions completed from insights; day-30 retention of users
who saw at least one insight vs. those who didn't.

---

### 22. "What to show" — choose the app's areas — Free (planned 2026-12-13)

**Problem.** The app does food, workouts and sleep. Many people want only one or two
(a calorie counter, or just a training log). Everything on screen for an area they never
use is clutter, unused reminders feel like nagging, and empty cards make the app look
half-used — the user leaves for a single-purpose competitor.
**What it is.** Settings → **"מה להציג"** (top of Settings): one switch per area. Turning
an area off **hides** it; nothing is deleted, and turning it back on restores it as it was.

| Area | Off hides | Default |
|---|---|---|
| Meals (nutrition) | Meals tab, nutrition card, meal reminders, calorie/macro insights, food widget lines | on |
| Workouts | Workouts tab, workout tile, workout reminders, training insights, Live Activity for workouts | on |
| Sleep | Sleep tab, sleep tile, bedtime/wake reminders, sleep insights, sleep Live Activity | on |
| Body weight | Weight tile, weigh-in sheet, weight trend in analytics | on |
| Schedule (calendar) | Calendar button, "today's schedule" card, event reminders | on |
| Insights | Insights card on Home (Analytics keeps them) | on |
| Water | (moves here from its own section) | off |
| Vitamins & minerals (Pro) | (moves here; shows only when available) | off |

**Rules.**
- At least **one** of Meals / Workouts / Sleep stays on (the switch of the last one is
  disabled, with a one-line reason). Home and Settings always stay.
- Off = hidden **and quiet**: its reminders are cancelled; on again = rebuilt from the
  saved schedule (through the existing notification pipeline — `NotificationCoordinator`).
- Insights and the weekly summary only use areas that are on; cross-area insights need
  both areas. A hidden area's data keeps counting nowhere it would surprise the user.
- A link or notification into a hidden area opens Home instead (no dead end).
- Analytics shows only the sections of areas that are on; the Today widget too.
- Stored in preferences, included in backup; no database change.
- Never a nag. One quiet line under the switches: "Turning areas off hides them —
  your data stays." Deep insights (Pro) list which areas they need.

**Onboarding (decision).** Option 1 — Settings only (cheapest, no new friction).
Option 2 — one multi-select on the goal step, "What do you want to track?", all ticked
by default (one tap to continue); it also skips the workout plan when Workouts is off and
the meal plan when Meals is off. **Recommended: 2** — the plan reveal is the activation
moment, and showing a calorie-only user a workout plan they didn't ask for wastes it.
**Business effect.** Keeps single-purpose users (the biggest group in calorie apps — a
guess, not measured) instead of losing them to a simpler app; makes the all-in-one
position a choice, not a burden. Free: personalisation is never paywalled.
**Metric.** Day-7 / day-30 retention of users with fewer areas vs. all (App Store
Connect cohorts can't split this — interviews / opt-in stats M3 later); feedback mentions
of "too much".
**Risk.** Fewer areas on = fewer cross-area insights, which are the Pro hook — mitigated
by defaults all on and by deep insights naming the area they need (no pressure).
Notification bugs when areas toggle — needs tests for cancel/rebuild.
**Needs.** No schema change, no network, no FF needed for safety beyond a
`ReleaseScope.showsAreaChoices` flag (on when it ships). Hebrew strings; RTL; render tests.

### 23. Intermittent-fasting timer — **Pro** · `proFasting` (built 2026-12-13, hidden)

**What.** Start / end a fast with 16:8, 18:6, 20:4 or a custom 12–24 h window; the start
can be set up to a day back. A centered Home card (ring, time left, end time, one-tap
start with the last preset), a fasting screen with the history, completed count,
average, longest and a day streak, and a "fast complete" notification at the target end
(follows the sound setting; skipped inside Shabbat mode's window). Settings → "What to
show" has its own switch for the Home card (on by default, L14 pattern like water and
vitamins); the paywall lists it.
**Why Pro.** Fasting is a top search term and the most common paid "extra" in the
competitor review; it costs us nothing to run, and the users who fast are the engaged
ones who log daily. It is not core logging, so free users lose nothing (rule 1).
**Needs.** Schema 5.0.0 table `SDFastingSession` (lightweight migration); backup 1.10.0
carries the fasts; `fasting_end` notification slot (not touched by calendar reschedules).
No network, no Health write. Hebrew strings; RTL checked in render tests.
**Metric.** Share of Pro trials that start a fast in week 1; fasts per active faster per
week; Pro conversion of fasters vs. non-fasters (App Store Connect + opt-in stats M3).
**Risk.** Health: fasting is wrong for pregnancy, diabetes, some medications and eating
disorders — the screen carries a "talk to a doctor / not medical advice" footer, custom
fasts are capped at 24 h, and the app never praises longer fasts. App Review: health
claims stay out of the store text. **Decide (me):** keep the 24 h cap; whether the
fasting window should also mute meal reminders (not built).

### 24. Body measurements + progress photos — **Pro** · `proMeasurements` (built 2026-12-13, hidden)

**What.** Waist, chest, hips, arm and thigh in cm (any subset, 10–300 cm, 0.1 cm), a
note and up to 4 photos from the library per entry. Analytics shows a trend card under
body weight (site picker, latest, change — neutral colour, never red) with "add" and
"all measurements"; the list edits and deletes. Hidden with the body-weight area (no own
switch: it belongs to that area under L14).
**Photos — decided.** On the device only: JPEG files in Application Support /
`ProgressPhotos`, re-encoded on import (max 1600 px, camera metadata incl. GPS dropped),
complete file protection, folder marked `isExcludedFromBackup` (no iCloud device backup).
The database row holds only photo ids, so iCloud sync, when switched on, never carries an
image (another device shows "this photo is on another device"). The **backup file
excludes photos and their ids** (size and privacy; it is plaintext JSON); restoring on the
same device keeps the photos an entry already has. "Delete all my data" deletes the
folder; deleting an entry or a photo deletes its file; orphan files are cleaned at launch.
No photo is analysed or uploaded — no AI.
**Why Pro.** Progress beyond the scale keeps people going after the weight plateaus
(day 30–90, when rule 3 says to ask for money). Competitors charge for it.
**Needs.** Schema 5.0.0 table `SDBodyMeasurement`; backup 1.10.0 (measurements without
photos); PhotosPicker (no photo-library permission prompt). Hebrew strings; RTL.
**Metric.** Entries per active Pro user per month; retention at day 60 of users with ≥ 2
entries vs. without.
**Risk.** Photos are sensitive: a leak would be serious — hence device-only, excluded from
every backup, and said plainly in the editor and on the backup screen. Users who expect
photos to move to a new phone will lose them: **decide (me)** whether to offer an
explicit, separate "export photos" later. Body-image sensitivity: changes are shown
neutrally, never judged.

### 25. Custom Home — build your own pages and widgets — Free core + **Pro** extras (planned 2026-12-13)

**Problem.** Home is one fixed list of cards. "What to show" (§22) can hide whole areas,
but nobody can say "calories first, then water, no schedule card". The iPhone has taught
people to arrange their own screen: long-press, drag, add from a gallery. A fixed
dashboard feels dated next to that, and the biggest competitor charges for a
customisable dashboard (MyFitnessPal Premium "Custom Dashboard" — check the current
offer before quoting it in marketing).
**What it is.** Home works like the iPhone home screen, and the app's iOS widgets can be
configured the way built-in ones can.

| Part | What | Tier | FF |
|---|---|---|---|
| H1 Edit mode | Long-press Home (or "Edit Home" in the floating +) → widgets jiggle; a small "−" removes; long-press a widget for its menu (Big / Regular, settings, move to page, remove); drag into rows; a minimal top bar with "+" (add widget, add page, reset) and "Done" | **Free** | `showsHomeEditor` |
| H2 Gallery | Two sections. **Cards** — the original Home cards, unchanged, full width: calories & macros (calories with the protein / carbs / fat bars; big adds the macro rings), schedule, water, fasting, quick stats, Apple Health, insights, macro rings. **Widgets** — one per metric: calories, protein, carbs, fat, water, today's plan, next workout, fast timer, workouts, streak, sleep, last night, weight, weight trend, steps, active energy, heart rate, insights, quick log. Each drawn as it will look; a card and its single widgets can sit side by side, or one instead of the other | **Free** (Pro widgets appear only when their feature is on) | `showsHomeEditor` |
| H3 Rows and big widgets | Home is a list of rows of 1–3 widgets; widths split by count (full / halves / thirds). Dropping a widget into a row of two shrinks them and adds the third; dragging one out lets the rest grow; a full row sends the fourth to a new row below; dropping between rows makes a new row. "Big" puts a widget alone in its row at double height, like an iOS Large widget | **Free** | `showsHomeEditor` |
| H4 Pages and widget settings | Up to 3 Home pages, swipe between them, page dots; first page = "Today"; rename pages ("Training", "Food"). Per-widget settings: show what's left to the goal, hide the trend line | **Pro** | `proCustomHome` |
| H5 Widgets you configure | The iOS widgets get an edit menu (AppIntent configuration): pick which numbers the Today widget shows; a new "My stats" widget (small/medium/large) where the user picks up to 4 stats | **Pro** (configuration) — the existing widgets stay free, unchanged | `proCustomHome` |
| H6 Interactive widget buttons | "+1 glass", "Weigh in", "Mark done" buttons right on the widget (iOS 17 interactive widgets) | **Free** | `showsHomeEditor` |
| H7 Home widgets on the iPhone | Every single-metric Home widget (19: calories, protein, carbs, fat, water, today's plan, next workout, fasting timer, workouts, streak, sleep, last night, weight, weight trend, steps, active energy, heart rate, insights, quick log) as its own iOS Home Screen widget, small / medium / large, drawn with the in-app widget's view; the key ones (calories ring, protein, water, steps, fasting timer, next workout, streak) on the Lock Screen too. Buttons where they fit: +1 glass, start / stop fast, quick log | **Free** (sizes are free, as in the app); fasting timer follows `proFasting` | `showsHomeEditor` (+ `proFasting`) |

**Why this split.** Arranging your own Home is now basic iPhone behaviour, so charging for
it would feel like a nag and hurt reviews — the free core (any widget, rows, widths, big,
the main page) is a retention and rating feature. Extra pages, per-widget settings and
configurable iOS widgets are "power user" extras: visible,
easy to explain on the paywall ("Build your own Home"), and they never hold back data or
an existing feature — matching the rule "charge only for new features". Interactive widget
buttons stay free because each tap is a log, which is what keeps people (and data in
insights, the real Pro hook).
**Rules.**
- Default layout = the original Home, card for card and pixel for pixel (nutrition with
  the macro bars, schedule, water, fasting, quick stats, Apple Health, insights) — what
  someone who never opens edit mode sees, and what "Reset" brings back (a render test
  compares it with the editor off). The new widgets are gallery choices; cards and
  widgets mix freely. A card is always alone in its row; dropping a widget on it puts
  the widget in a row of its own beside it. With the editor off, Home draws today's combined
  cards exactly as before. "Reset to default" sits in the "+" menu, with a confirmation.
- Every widget has four clean layouts from the same reading: ⅓ width, ½ width, full width
  and big. Each shows its result properly — the value with its unit, the goal and
  progress, what the number means, and a tiny trend where there is one — leading-aligned
  like iOS widgets, 20 pt rounded containers, an icon and accent per category. Text that
  can't fit at a large size falls back to a shorter form, never a cut-off word.
- No empty boxes: a widget with nothing to show says why in one line ("Nothing logged
  yet", "Not fasting right now", "Connect Apple Health…"). Health and insight widgets
  step aside outside edit mode while they have nothing (their row's others grow), as
  today's cards did.
- Widgets of an area turned off in "What to show" (§22), or of water / fasting switched
  off, disappear from Home and the gallery; the layout remembers them and they come back
  in place. Hidden widgets don't take room in a row.
- Pro locked: pages 2–3 are kept but hidden (never deleted), settings fall back to the
  defaults; Pro widgets show the existing Pro badge entry, not an empty box. Unlocking
  restores everything as it was.
- Live cards (workout in progress, sleep in progress) are not part of the layout — they
  always appear at the top while active.
- Empty Home is not allowed: removing the last widget shows a one-line hint and the "+".
- RTL: rows fill right-to-left in Hebrew; drag and page swipe follow the reading order.
- Accessibility: VoiceOver actions "Move up / Move down / Join the row above / Own row /
  Remove / Big" on each widget in edit mode (drag alone is not accessible); Dynamic Type
  at the largest sizes draws one widget per row, and the widget grows to show it all.
- Removing a widget shows "Removed · בטל" for a few seconds. Dragging near the top or
  bottom of a long Home scrolls it.
- Motion: rows re-pack live while a widget hovers (spring), jiggle in edit mode (off with
  Reduce Motion); haptics on pick-up and drop, like iOS.
**Data.** The layout is a small Codable value (format 2: pages → rows → widget kind +
big + settings) kept in preferences — no SwiftData schema change (V5 stays). Format 1
(pages → cards with sizes) is moved to rows automatically: combined cards split, small
pairs share a row, large becomes big. Included in the backup (1.12.0; a 1.11.0 file's
layout is migrated on restore). The widget views live in `WellnessWidgetsUI` and draw
plain readings, so the iOS widgets reuse them. Widget configuration lives in the widget's own AppIntent configuration (iOS keeps
it). Card kinds have stable string ids so new app versions can add cards without breaking
old layouts; unknown ids are skipped.
**Business effect.** Free core: more reasons to open Home daily, better App Store
reviews ("I made it mine"), a store screenshot that shows off. Pro extras: one more
concrete line on the paywall, aimed at the most engaged users who are also the likeliest
payers. Widgets with buttons put logging one tap away from the iPhone home screen — the
cheapest retention lever there is.
**Metric.** Share of users who open edit mode within 14 days; day-30 retention of editors
vs non-editors (interviews / opt-in stats M3 until measurable); widget installs (WidgetKit
can't report this without stats — interviews); paywall conversion where the entry point is
the sizes/pages lock.
**Risk.** Complexity and bugs in drag-and-drop (RTL especially) — mitigated by a
pure, tested layout model and VoiceOver move actions as a fallback. Users breaking their
Home — "Reset to default". Pre-launch scope creep — everything is behind flags, both
`false` until you decide (H1/H2/H6 could ship in v1.0 or v1.1; H3–H5 with Pro).
**Needs.** No network, no schema change, no new permissions. Hebrew strings with plural
address; RTL render tests; WidgetKit AppIntents (iOS 17+, already the minimum).
**Built (2026-12-14, H7, hidden).** One widget per kind rather than one widget with a
kind picker: each kind is findable in the iOS gallery by its own name, and the gallery
preview shows that kind. Rules as built:
- Not in the gallery while `showsHomeEditor` is off; the fasting timer only while
  `proFasting` is on (locked users see it with a "part of Pro" note, as in the app's gallery).
- Small / medium / large are the in-app ½, full and big layouts, all free — sizes are free
  in the app since the 2026-12-14 redesign (`HomeScreenWidgetKind.largeIsPro` = false keeps
  the switch).
- A hidden "What to show" area (or water off) leaves its widgets placed but saying
  "turned off"; iOS can't remove a placed widget.
- Before the app has written any data the gallery shows sample numbers; a placed widget
  asks to open the app.
- Taps (+1 glass, start / stop fast) show on the widget at once and reach the app's data
  when it next opens; meal and weigh-in open the app.
- Kind ids (`Home.<id>`) are stable: renaming one blanks placed widgets.
- The numbers are the in-app widget's own reading from the snapshot (one test checks every
  kind against `HomeWidgetReading.make`); the insight is worded by the app, in its language.
- Per-widget settings (Pro): widgets that have them in the app get an iOS edit menu —
  "show what's left" (calories, macros, water) and "hide the trend" (those plus workouts,
  sleep, weight). Applied only while Pro Custom Home is unlocked, as in the app; without
  it the menu is there, the widget draws the defaults and says "Settings need Pro" in one
  line (iOS can't hide an edit menu per user; separate free/Pro kinds would make users
  re-add their widgets on upgrade).
- Controls (iOS 18, Control Center / Lock Screen / Action button): "+1 glass of water"
  (no unlock needed), "Log a meal" (opens the app), "Start or stop fast" (Pro fasting).
  Plus "Log a favourite meal" (asks which meal). FF `showsWidgetControls` (free), compiled
  in by one build setting, `WELLNESS_WIDGET_CONTROLS = YES` (docs/RELEASE.md; a test fails
  if they drift).
- StandBy: StandBy on iPhone shows only small widgets, scaled up, background removed and
  red-tinted at night. There the small Home widgets switch to one big numeral with a goal
  bar (a running fast ticks), drawn in the tint's shades in night mode. A "Today at a
  glance" widget (small / medium) shows calories, water, the running fast and today's next
  workout.
- Favourite meals ranking counts "most logged" by the template each meal was logged from
  (an App Group meal id → template id map, `MealTemplateLinks`, kept 14 days; `Meal` has
  no metadata field and its note is the user's text), so renamed meals still count.
- Fasting Live Activity (Pro F5, `proFasting` + the fasting switch): Lock Screen,
  Dynamic Island (compact / minimal / expanded) and the Watch Smart Stack — time fasted
  live, a ring to the goal, the goal's time, "Stop fast". Starts and ends with the fast
  from the app, the widget button, the control and its own Stop button (Live Activity
  intents run in the app, no opening needed). Rest timer: already in the workout Live
  Activity (exercise, set x/y, rest countdown — Lock Screen, Dynamic Island, Watch).
- Apple Watch complications (built 2026-12-14, **not shipped yet**): calories ring, water,
  fast timer, next workout — circular / rectangular / inline / corner. New targets
  `WellnessWatch` (Watch app) + `WellnessWatchWidgets`, scheme `WellnessWatch`; the iPhone
  sends `WatchGlance` over WatchConnectivity whenever the widget snapshot is written.
  The Watch app is embedded only with `ReleaseScope.showsWatchApp` (false; the "Embed
  Watch app" phase reads it). Developer-account steps: `docs/RELEASE.md` §2 — **me**.
  The iPhone sends on launch, on every snapshot write and after the background refresh;
  an asleep Watch with a complication on its face is woken within the daily budget
  (≤ every 30 min, 5 kept for fast start/stop). There is no HealthKit background
  delivery in the app, so Health changes reach the Watch with the next refresh/launch.
- Watch app screen and actions (built 2026-12-14, not shipped — `showsWatchApp`): pages
  the Digital Crown scrolls — calories ring with "עודכן ב־…" and the top 3 favourite
  meals (tap to log), water with "+1 כוס מים", the fast with start / stop (only while
  Pro fasting is on and unlocked on the iPhone), the next workout. Taps go over the same
  WatchConnectivity session as the glance (no second channel; P2 was notification
  buttons): a message when the iPhone is reachable (wakes the app, written at once),
  queued user info when not. Each tap keeps one id end to end, joins the widget tap
  queue and is written by the same inbox, so a replay is written once (a ledger of
  written ids); the Watch shows it on top at once and drops it when a glance lists it as
  written (given up after a day). The Watch follows the iPhone app's pinned language
  (Hebrew, RTL). Hardening: no session yet → the tap waits and goes on activation; no
  iPhone app → buttons dimmed, taps refused; the iPhone out of reach mid-send → the
  message falls back to user info (written once); an older glance arriving late never
  replaces a newer one; after an iPhone restore the first glance always goes.
- Favourite meals (free): "ארוחות מועדפות" widget (medium 3, large 4) — favourite
  templates first, then the most logged this week — each with a log button, plus a
  "log a favourite meal" control that asks which meal. A tap is queued with the meal's
  numbers (today's calories move at once) and logged from the template when the app
  opens; the meal id comes from the tap, so a replay never logs twice.
- Midnight and DST: widget days are calendar days (`LocalDate`), tested across Israel's
  2026 DST changes; the water window uses wall-clock hours.
- Stale data: 6 hours without the app writing → today's-number widgets (and Watch
  calories / water) add "פתחו את האפליקציה לעדכון"; clocks and plans don't.
- Hebrew widget copy to proofread: `docs/WIDGET_COPY_PROOFREAD.md` — **me**.
- VoiceOver: Lock Screen forms, Live Activities and Watch complications read one
  phrase — "1,200 מתוך 2,670 קלוריות", "צום מ־08:00, היעד ב־00:00" (`WidgetSpeech`).
  Home Screen widgets use the shared view's own summary (custom-home).
- "קלוריות ומאקרו" (combined nutrition) Home Screen widget, medium and large, drawn with
  the shared `HomeNutritionWidgetView`; large adds macro goals and the week's trend.
- Smart Stack: the fast timer rises while a fast runs, next workout an hour before it,
  water from 13:00–21:00 while under the goal.
- A running fast ticks live (system timer), on the Home Screen and the Lock Screen.
- Lock Screen forms are the shared `HomeWidgetAccessoryView`; values hide on a locked phone
  when the user asks iOS to (privacy-sensitive).

**How to review F6 on the phone (for you).** Install the review build (both flags on).
Hebrew UI terms; tick each line.
1. **Nothing changed for someone who never edits.** Open the app → "בית". It should be
   exactly the Home you know: nutrition with the bars, schedule, water, fasting, the
   workouts / sleep / weight row, Apple Health, insights. The only new thing is the round
   "+" at the bottom.
2. **Enter edit mode.** Tap "+" → "עריכת הבית" (or long-press any card). Cards jiggle,
   a bar appears on top with "+" and "סיום".
3. **Move.** Drag a card or widget to a new place. The others make room as you go. Let
   go outside any card: it should go back, not stay faded.
4. **Remove + undo.** Tap the "−" on a card → "„…” הוסר" appears at the bottom with
   "בטלו". Tap "בטלו": it comes back where it was.
5. **Gallery.** Top "+" → "הוספת ווידג׳ט". Check: the search field, two sections
   "כרטיסים" (the original cards) and "ווידג׳טים" (the 19 new ones), your own numbers in
   the previews, and the dimmed "כבר בבית" on what's already on Home. Add two small
   widgets.
6. **Rows and size.** Drag a small widget beside another one: they share a row (up to
   three). In edit mode, long-press a widget: the menu has "רגיל" / "גדול",
   "הגדרות הווידג׳ט" (Pro widgets) and "העברה לעמוד „…”" (with a second page).
7. **Water / fasting widgets.** Add the water widget: the "+" is a small round button in
   its corner and never covers "0 כוסות". Tap it: a glass is added.
8. **Pages.** Top "+" → "הוספת עמוד". Swipe between pages; the dots at the bottom follow.
   Rename with the pencil. An empty page shows "מחיקת העמוד"; deleting a page with
   widgets asks "למחוק את העמוד?" first.
9. **"מה להציג".** Settings → "מה להציג" → turn off sleep. Sleep widgets disappear from
   Home; a page that only had sleep widgets says they're hidden there.
10. **Reset.** Edit mode → top "+" → "איפוס" → "איפוס לברירת המחדל". Home is the original
    again (step 1).
11. **VoiceOver (optional).** In edit mode with VoiceOver on, swipe up/down on a widget:
    "הזזה למעלה", "הזזה למטה", "צירוף לשורה שמעל", "שורה נפרדת", "הסרה מהבית".
12. **Backup.** Settings → backup → export, then restore it: your layout comes back.
Report anything that looks off with the step number.
**How to review the widgets on the phone (for you).** Install the review build (all
flags on, and the controls: `WELLNESS_WIDGET_CONTROLS=YES`). Open the app once first, so
the widgets have numbers. Tick each line; report anything off with the step number.
1. **Gallery.** Long-press the Home Screen → "+" → search "Wellness". You should see the
   Home widgets (calories, protein, water, fasting timer, …), "קלוריות ומאקרו",
   "ארוחות מועדפות" and "היום במבט אחד", each in the sizes it offers. Add calories small,
   water small and "ארוחות מועדפות" medium.
2. **Numbers match the app.** The calories widget shows the same number as "בית"; log a
   meal in the app, go to the Home Screen: it updates within a few seconds.
3. **Water button.** Tap "+" on the water widget twice: 2 glasses added at once; open the
   app: "מים" shows them (not 4).
4. **Favourite meals.** Mark a meal template as favourite in the app. On the widget, tap
   "+" beside it: the calories at the top go up at once. Open the app: the meal is in
   today's meals once, at the time you tapped.
5. **Fasting (Pro).** Add the fasting-timer widget, tap start: it ticks; the Lock Screen
   and Dynamic Island show the fast; "עצירה" on the Lock Screen ends it without opening
   the app.
6. **Lock Screen.** Edit the Lock Screen → add calories (round), next workout
   (rectangle) and streak (line). Lock the phone: they read; with "Show on Lock Screen
   when locked" off in iOS settings, the numbers hide.
7. **Controls.** Control Center → "+" → add "+1 כוס מים" and "רישום ארוחה מועדפת" (it
   asks which meal). Tap each from the Lock Screen: water is added without unlocking; the
   meal is logged when the app next opens.
8. **StandBy.** Charge the phone on its side, locked. Swipe to the widgets: the small
   calories widget shows one big number; add "היום במבט אחד". At night (or in a dark
   room) everything turns red and still reads.
9. **Smart Stack.** Put calories, fasting and next workout in one stack. An hour before a
   planned workout it rises to the top; while a fast runs the timer does.
10. **Old data.** Leave the phone a night without opening the app: in the morning
    today's numbers are 0, and after 6 hours the widgets add "פתחו את האפליקציה לעדכון".
11. **Hebrew.** Every widget, in every size, right to left, no cut words — the list to
    proofread is `docs/WIDGET_COPY_PROOFREAD.md`.
12. **Flags off.** Install a build with the default flags: only the first-release widgets
    are in the gallery (Today, Next up, Week, Streak and the three Lock Screen ones),
    and no controls.
13. **Apple Watch (when `showsWatchApp` is on).** Add a calories complication: it shows
    the iPhone's number within a few minutes of a change. Open the Watch app: turn the
    Digital Crown through calories, water, fast, next workout (Hebrew, right to left).
    Tap "+1 כוס מים" with the iPhone away (flight mode): the number goes up at once;
    turn the iPhone back on and open the app: one glass added, not two. Same for a
    favourite meal and start / stop fast.

## Dropped

**AI photo logging** — decided 2026-12-12: photo calorie estimates are not accurate
enough to trust. Competitors use it as a headline; our answer is quick add + barcode +
a good Israeli catalog.

## Decisions needed from you

| # | Decision |
|---|---|
| 3 | Barcode result: editor first, or save directly? |
| 4 | Tzameret licence check |
| 5 | Wording of the single delete button |
| 6 | Contact email for feedback |
| 8 | Default Shabbat times; Hebrew wording check |
| 10 | Ask App Review about iCloud and health data |
| 11 | Usage stats: yes / no |
| 16 | Final prices, early-user gift |
| 17 | Watch app free or Pro |
| 20 | W-6: find an Israeli certified trainer to review the programs |
| 20, 21 | New Pro candidates: `proSmartProgression`, `proDeepInsights` |
| 23, 24 | New Pro candidates: `proFasting`, `proMeasurements`; fasting cap 24 h; photo export later or never |
