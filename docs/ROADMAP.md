# Roadmap

The order of work from today to a launched, then paying, app. Rewritten 2026-12-12:
the old engineering-only roadmap (with its Flutter-era epics) is archived in
`docs/archive/ROADMAP_2026-12.md`. Old item ids that `docs/ISSUES.md` or
`docs/DEBUG.md` still cite (A1, C5, G1, the Epic O spec, …) live there.

**Owner:** unmarked = Claude; **me** = needs you (account, money, legal, a device, a
decision, Hebrew copy). **Priority:** P0 blocks the phase, P1 should be in it, P2 nice
to have. **Size:** S / M / L.

Each feature's business brief (free or Pro, what it needs, metric, risk) is in
`docs/FEATURE_BRIEFS.md`. **FF** = feature flag in `ReleaseScope`; every paid feature
has one (`pro…`), `false` = hidden in the free app, `true` = on for paid.

Business context for the order: free launch in Israel first, charge later for new
features only, trainer platform as a separate product once there is demand.
Competitor picture: Hebrew calorie apps (Kaloria and others) win on food database size,
barcode and AI photo logging (which we skip: not accurate enough); Hebrew workout apps (FitIL, FitShare) are free. Our edge
is food + workouts + sleep + plans in one app, private, deep on iPhone and Watch.

---

## Phase 0 — Consolidate (about 1 week)

| Id | Item | Pri | Size | Owner |
|---|---|---|---|---|
| Z1 | Merge `finish-credits-*` → `6` → `main`, push; `main` becomes the release branch | P0 | S | **me** (go-ahead) |
| Z2 | Rewrite the roadmap (this file) without Flutter-era items | P0 | S | **[DONE 2026-12-12]** |
| Z3 | Device pass on the notification system: sleep-goal alert has no action buttons; meal Approve / Remove / Snooze and workout Start act from the notification; reminder sound and vibration toggles change already-scheduled reminders; rest-timer beep audible | P1 | S | **me** |
| Z4 | Device pass on the generated program: fresh onboarding; templates show sets × reps @ weight and rest; fat loss vs. muscle gain visibly differ; a finished set starts the prescribed rest | P1 | S | **me** |
| Z5 | Native Hebrew review of Claude-written strings | P0 | M | **me** |
| Z6 | Clear open `docs/DEBUG.md` doc findings (DOC-7: the status commands still run the old Flutter tools) | P2 | S | **[DONE 2026-12-12]** (no Flutter left in the commands) |

## Phase 1 — Ready to launch (2–4 weeks)

| Id | Item | Pri | Size | Owner |
|---|---|---|---|---|
| F1 | **Quick add**: log calories (optional protein / carbs / fat) without picking a food, for anything missing from the catalog | P0 | S | **[DONE 2026-12-12]** |
| F2 | **Copy a day or a meal** ("same as yesterday") into another day | P1 | S | **[DONE 2026-12-12]** |
| F3 | **Hold back for Pro**: FF `proThemeEditor` and `proMicronutrients` = `false` (keep the 3 preset themes free). Long analytics and the adaptive target stay free (decided 2026-12-12). Hidden, so they can return as paid features without taking anything away | P1 | S | **[DONE 2026-12-12]** |
| F4 | **One reset button** (FR-E): merge Delete Profile and Delete All Data into one clear action | P1 | S | **me** (pick wording) **[DONE 2026-12-12]** |
| I-1 | **Fix insights on partly logged days** (BR-1): count only days that look complete | P0 | S | **[DONE 2026-12-12]** |
| I-4 | Insight tone rules: positive first; never praise eating far below target | P1 | S | **[DONE 2026-12-12]** |
| I-3 | "Log 3 more days for your first insight" for new users | P2 | S | **[DONE 2026-12-12]** |
| O-1–O-8 | **Onboarding**: welcome screen; goal first; fill from Apple Health; skippable optional steps; plain Hebrew summary with the week's plan; reminder soft-ask; plan reveal + first action; "not medical advice" on the summary (`docs/FEATURE_BRIEFS.md` §19) | P1 | M | **[DONE 2026-12-12]** |
| W-1 | Session length choice: 30 / 45 / 60 minutes | P1 | S | **[DONE 2026-12-12]** |
| W-2 | Beginners' first session: "find your weight — start light" instead of a number | P1 | S | **[DONE 2026-12-12]** |
| W-4, W-5 | "Why this plan" note; known split names in Hebrew | P2 | S | **[DONE 2026-12-12]** |
| W-6 | An Israeli certified trainer reviews the generated programs | P2 | — | **me** |
| L1 | Paid Apple Developer account; final bundle ID and app name | P0 | S | **me** |
| L2 | Fill `LegalInfo` (name, email), build and publish `site/`, set privacy / accessibility URLs | P0 | S | **me** + Claude |
| L3 | App Store Connect: privacy label, age rating, regulatory status, non-trader (Israel only), store texts from `docs/STORE_LISTING.md` | P0 | S | **me** |
| L4 | Screenshots (6.9", Hebrew) from the screenshot tour | P0 | S | |
| Q1–Q4 | **Barcode scanning** — see Epic Q below. Biggest gap against Hebrew calorie apps | P1 | M | **[DONE 2026-12-12]** |
| L5 | Grow the Israeli food catalog from **Tzameret** (Ministry of Health national nutrition database, `data.gov.il` dataset `nutrition-database`): 4,500+ foods, ~1,400 Israeli recipes, household measures, 74 nutrients. **Free, open licence, no application** (checked 2026-12-13); credit "מאגר צמרת, משרד הבריאות" in the app. Import a curated set (common foods + recipes) into the catalog | P0 | M | **DONE** 2026-12-13: 4,153 foods, 3,865 with household measures |
| L6 | Feedback button in Settings (pre-filled email or form) | P1 | S | **[DONE 2026-12-12]** |
| L7 | TestFlight beta, 20–50 people, 1–2 weeks; Release build tested on the iOS 18 phone | P0 | M | **me** |
| L8 | Review notes for App Review (no login, Apple Health, data on device, Hebrew) | P1 | S | **[DONE 2026-12-13]** ready to paste in `docs/STORE_LISTING.md` (name-search line pending L10) |
| L9 | **Rating prompt**: Apple's `requestReview` after a good moment (finished workout, goal met, 7th logged day); never on first sessions, at most Apple's limit | P0 | S | **[DONE 2026-12-13]** |
| L10 | **Food search by name in Open Food Facts** when the local list has no match (Israeli products); only the search text is sent; results go through the food editor | P0 | M | **[DONE 2026-12-13]** (search.openfoodfacts.org; only the search text is sent) |
| L11 | **Recipe builder**: combine foods into a dish with total servings; per-serving nutrition; log by serving | P0 | M | **[DONE 2026-12-13]** (no schema change; backup 1.9.0) |
| L12 | **Share card**: weekly summary / new personal best as an image (ShareLink), app name on it, no personal data beyond what the user chooses | P1 | S | **[DONE 2026-12-13]** |
| L13 | **Store keywords** (Hebrew ASO) and the listing text; review notes (L8) | P0 | S | **[DONE 2026-12-13]** Option A chosen: "WellnessX: ספירת קלוריות" / "תוכנית אימונים, ברקוד, שינה" — check the name is free in App Store Connect (L1) |
| L14 | **"What to show" preferences** (FEATURE_BRIEFS §22): Settings switches to hide Meals / Workouts / Sleep / weight / schedule / insights / water / vitamins; hidden = quiet, data kept; onboarding "what to track" question (**option 2 chosen 2026-12-13**) | P1 | M | **DONE** 2026-12-13 (onboarding option 2 included) |

## Phase 2 — Launch v1.0 (free, Israel)

| Id | Item | Pri | Size | Owner |
|---|---|---|---|---|
| R1 | Submit; handle any rejection in Resolution Center | P0 | S | **me** |
| R2 | 2–3 Hebrew social posts a week; reach gyms and trainers | P1 | M | **me** |

## Phase 3 — Learn (v1.1–1.2)

| Id | Item | Pri | Size | Owner |
|---|---|---|---|---|
| M1 | Weekly look at App Store Connect analytics: page → download, day 1 / 7 / 30 retention | P0 | S | **me** |
| M2 | 5–10 user interviews; "how disappointed would you be" survey after ~14 days | P0 | S | **me** |
| P1 | **iCloud sync on** (groundwork done, `ReleaseScope.syncsToICloud`). Ask App Review about guideline 5.1.3(ii) first; steps in `docs/ICLOUD_SYNC.md` | P1 | M | **me** (ask Apple) + Claude |
| M3 | Optional opt-in anonymous usage stats (e.g. TelemetryDeck); privacy label and policy updated in the same release | P2 | S | **me** (decide) |
| W1 | **Weekly summary** notification (Saturday night or Sunday morning): workouts, average kcal, weight change, from existing insights | P1 | S | **[DONE 2026-12-12]** |
| W2 | **Shabbat mode**: no reminders from Friday afternoon to Saturday night (fixed times or by city), built on quiet hours | P1 | S | **me** (times) **[DONE 2026-12-12]** |
| W-3 | **Swap exercise** in a session and a template (same pattern, available equipment) | P1 | M | **[DONE 2026-12-12]** |
| I-2 | One action per insight (protein → high-protein foods, sleep → bedtime reminder, …) | P1 | M | **[DONE 2026-12-12]** |
| I-5 | Insight cooldown + "not relevant" dismiss | P2 | S | **[DONE 2026-12-12]** |
| W3 | **Water tracking**: glasses per day vs. a goal; dashboard and widget | P2 | S | **[BUILT 2026-12-13, FF `showsWaterTracking` off]** |
| Q5 | Barcode follow-ups: label photo for not-found products; contribute back to Open Food Facts | P2 | M | **[label photo BUILT 2026-12-13, FF `showsLabelScan` off — check Hebrew text reading on a real iPhone]**; contribute-back open |

## Phase 4 — Start charging (v1.3+)

| Id | Item | Pri | Size | Owner |
|---|---|---|---|---|
| $1 | Osek patur registration; accountant on VAT and Apple income | P0 | S | **me** |
| $2 | Paid Apps agreement, bank and tax forms, Small Business Program (15%) | P0 | S | **me** |
| $3 | Pro subscription with StoreKit 2 behind a `ReleaseScope` flag: paywall with terms / privacy links, restore purchases; early users kept whole via `AppTransaction.originalAppVersion` | P0 | M | **[BUILT 2026-12-13, FF `proSubscription` off]** — products / prices to set in App Store Connect |
| $4 | Pro features — **new** ones only (candidates: the theme editor and Vitamins & minerals held back in F3, deeper insights `proDeepInsights` (I-7), smart progression with deloads `proSmartProgression` (W-7); long analytics and the adaptive target stay free). Never lock what free users already have | P1 | L | **[smart progression + deep insights BUILT 2026-12-13, FFs off]**; trainer review of progression rules (W-6) |
| $5 | Price around ₪14.90 / month or ₪79–99 / year (under Kaloria's ₪29.90 / ₪99.90); test with price experiments | P1 | S | **me** |

## Phase 5 — When there is demand

| Id | Item | Pri | Size | Owner |
|---|---|---|---|---|
| F5 | **Pro candidates from the competitor review (2026-12-13):** intermittent-fasting timer — **BUILT, behind FF** `proFasting` (2026-12-13); body measurements + progress photos (on device) — **BUILT, behind FF** `proMeasurements` (2026-12-13; schema 5.0.0, backup 1.10.0, FEATURE_BRIEFS §23–24); a dietitian channel like the trainer platform (interviews first) — open | P2 | M | me (turn the FFs on with Pro; cap / photo-export calls) |
| F6 | **Custom Home** (FEATURE_BRIEFS §25): iPhone-style edit mode — reorder / remove / add cards from a gallery, reset (free, FF `showsHomeEditor`); card sizes, up to 3 pages, configurable "My stats" widget (Pro, FF `proCustomHome`); interactive widget buttons (free). Layout in preferences, no schema change | P1 | L | H1–H4 built 2026-12-13, redesigned 2026-12-14 (single widgets in rows of 1–3, big widgets, live re-pack, clean edit mode, shared `WellnessWidgetsUI`; pages + widget settings Pro; layout format 2, backup 1.12.0); H5–H6 widgets in a parallel branch; both FFs `false` — **me**: decide v1.0 or v1.1 for the free part, check drag / page swipe on a device; widgets H5–H6 built 2026-12-13 (buttons, "Today, your way", "My stats"); H7 built 2026-12-14 (every Home widget on the Home Screen, 7 on the Lock Screen, start / stop fast) — check on a real home screen; 2026-12-14: original Home is the default, flags-off parity with the working branch verified, review checklist in FEATURE_BRIEFS §25 — **me**: walk the checklist on the phone, then approve the merge — **me**: decide v1.0 or v1.1 for the free part |
| P2 | Watch actions through the iPhone: reminder buttons from the wrist, compact Watch Live Activity (workout, sleep) | P1 | S | **[BUILT 2026-12-13]** — check on a paired Watch (**me**) |
| P3 | Watch app: in-progress workout on the wrist (Digital Crown sets, rest haptics, live heart rate via `HKWorkoutSession`), today's meals with "Log", complications. Works without the phone once P1 is on | P2 | L | **me** (paired Watch) |
| T | **Trainer platform** — separate product, `docs/TRAINER_PLATFORM_PLAN.md`. Gate: 10 trainer interviews, a no-server pilot (trainer builds plans, sends the backup file over WhatsApp, trainee imports), and 3+ trainers willing to pay | — | L | **me** (gate) |

---

## Epic Q — Barcode scanning

Scan a product in Add Food; if it is known, add it; if not, enter it by hand.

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
First network call in the app: privacy label stays "not collected" (nothing personal
is sent), but the privacy policy must mention the lookup.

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

---

## Parked (no phase until users ask)

| Item | Note | Owner |
|---|---|---|
| Stale nutrition on food edit (old A3) | Editing a food leaves logged meals with the old values (a receipt). Proposed: a notice "X meals still use the old values" with a recalculate button | **me** (decide) |
| Onboarding schedule builder (old Epic O) | `SchedulePreferences` and the explicit schedule step are not built; the O-bugs were fixed on `5.5`. Full spec in the archived roadmap | **me** (decide) |
| E2E for the solo core loop (old E3) | XCUITests for meal, workout, sleep, calendar; needs attended simulator runs | **me** (go-ahead) |
| Interaction coverage for tap-only screens (old E4) | Onboarding, event sheet, exercise picker, template editor are 20–31% covered | |
| Code health | Open items in `docs/DEBUG.md` (e.g. ARC-14 unused `WellnessSync`, ARC-15 duplicated editor rows) | |
| Android version | About two thirds of Israeli phones; only after the iPhone app proves itself | **me** (decide) |
| Imperial units, primary dashboard metric | Product decisions in `docs/STATUS.md` | **me** |

## Out of scope

Social features, Google Fit, body measurements (waist, body fat).
**AI photo logging** — decided 2026-12-12: not accurate enough to trust for calories.
