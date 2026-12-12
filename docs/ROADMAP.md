# Roadmap

The order of work from today to a launched, then paying, app. Rewritten 2026-12-12:
the old engineering-only roadmap (with its Flutter-era epics) is archived in
`docs/archive/ROADMAP_2026-12.md`. Old item ids that `docs/ISSUES.md` or
`docs/DEBUG.md` still cite (A1, C5, G1, the Epic O spec, …) live there.

**Owner:** unmarked = Claude; **me** = needs you (account, money, legal, a device, a
decision, Hebrew copy). **Priority:** P0 blocks the phase, P1 should be in it, P2 nice
to have. **Size:** S / M / L.

Business context for the order: free launch in Israel first, charge later for new
features only, trainer platform as a separate product once there is demand.
Competitor picture: Hebrew calorie apps (Kaloria and others) win on food database size,
barcode and AI photo logging; Hebrew workout apps (FitIL, FitShare) are free. Our edge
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
| Z6 | Clear open `docs/DEBUG.md` doc findings (DOC-7: the status commands still run the old Flutter tools) | P2 | S | |

## Phase 1 — Ready to launch (2–4 weeks)

| Id | Item | Pri | Size | Owner |
|---|---|---|---|---|
| L1 | Paid Apple Developer account; final bundle ID and app name | P0 | S | **me** |
| L2 | Fill `LegalInfo` (name, email), build and publish `site/`, set privacy / accessibility URLs | P0 | S | **me** + Claude |
| L3 | App Store Connect: privacy label, age rating, regulatory status, non-trader (Israel only), store texts from `docs/STORE_LISTING.md` | P0 | S | **me** |
| L4 | Screenshots (6.9", Hebrew) from the screenshot tour | P0 | S | |
| Q1–Q4 | **Barcode scanning** — see Epic Q below. Biggest gap against Hebrew calorie apps | P1 | M | |
| L5 | Grow the Israeli food catalog: check Tzameret (Ministry of Health) licence, then import common Israeli foods | P1 | M | **me** (licence) + Claude |
| L6 | Feedback button in Settings (pre-filled email or form) | P1 | S | |
| L7 | TestFlight beta, 20–50 people, 1–2 weeks; Release build tested on the iOS 18 phone | P0 | M | **me** |
| L8 | Review notes for App Review (no login, Apple Health, data on device, Hebrew) | P1 | S | |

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
| Q5 | Barcode follow-ups: label photo for not-found products; contribute back to Open Food Facts | P2 | M | |

## Phase 4 — Start charging (v1.3+)

| Id | Item | Pri | Size | Owner |
|---|---|---|---|---|
| $1 | Osek patur registration; accountant on VAT and Apple income | P0 | S | **me** |
| $2 | Paid Apps agreement, bank and tax forms, Small Business Program (15%) | P0 | S | **me** |
| $3 | Pro subscription with StoreKit 2 behind a `ReleaseScope` flag: paywall with terms / privacy links, restore purchases; early users kept whole via `AppTransaction.originalAppVersion` | P0 | M | |
| $4 | Pro features — **new** ones only (candidates: AI photo logging, longer analytics, advanced insights). Never lock what free users already have | P1 | L | **me** (pick) + Claude |
| $5 | Price around ₪14.90 / month or ₪79–99 / year (under Kaloria's ₪29.90 / ₪99.90); test with price experiments | P1 | S | **me** |

## Phase 5 — When there is demand

| Id | Item | Pri | Size | Owner |
|---|---|---|---|---|
| P2 | Watch actions through the iPhone: reminder buttons from the wrist, compact Watch Live Activity (workout, sleep) | P1 | S | |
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
| Deloads and periodization (old I2) | Templates are static; double progression only | |
| E2E for the solo core loop (old E3) | XCUITests for meal, workout, sleep, calendar; needs attended simulator runs | **me** (go-ahead) |
| Interaction coverage for tap-only screens (old E4) | Onboarding, event sheet, exercise picker, template editor are 20–31% covered | |
| Code health | Open items in `docs/DEBUG.md` (e.g. ARC-14 unused `WellnessSync`, ARC-15 duplicated editor rows) | |
| Android version | About two thirds of Israeli phones; only after the iPhone app proves itself | **me** (decide) |
| Imperial units, primary dashboard metric | Product decisions in `docs/STATUS.md` | **me** |

## Out of scope

Social features, Google Fit, body measurements (waist, body fat).
