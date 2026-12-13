# App Store listing — Hebrew (first release)

Copy-paste into App Store Connect. Limits are Apple's; counts checked 2026-12-12.
No medical claims anywhere (see `docs/APP_STORE_GUIDE.md` §2). **me** = needs you.

## ASO research (L13, 2026-12-13)

What the Israeli store shows for Hebrew calorie / training searches (from store pages
and web search; **no search-volume numbers** — Apple's popularity scores are only in
Apple Search Ads / paid ASO tools, so every "most searched" below is a guess):

| App | Name / subtitle pattern | Note |
|---|---|---|
| Kaloria (kaloria ltd) | "קלוריה-מחשבון קלוריות ישראלי" | Market leader for Israeli food; barcode, AI photo; paid tiers |
| CalBuddy | "CalBuddy - מחשבון קלוריות" | Israeli dishes, AI photo |
| MAZON AI | "MAZON AI - מעקב קלוריות" | Photo logging, subscription |
| Cali | "Cali - AI מעקב תזונתי" | Subscription |
| Be On Green | "Be On Green: מעקב אוכל כשר חכם" | Kosher angle |
| FitBuddy | "FitBuddy - המאמן האישי שלך" | Training plan + AI coach, 14-day trial |
| Progress Gym, Reps | English names, Hebrew descriptions | Training only |

Takeaways:
- Every Hebrew calorie app is **brand + "מחשבון קלוריות" / "מעקב קלוריות"**; the
  training apps don't do food and the calorie apps don't build training plans. Our
  gap is the **combination** — say "קלוריות" and "אימונים" both, in name + subtitle.
- Apple combines single words from name, subtitle and keyword field into phrases, so
  the keyword field holds **single base words** (no spaces, no ו/ה prefixes).
  Hebrew prefix and ktiv male/haser handling by Apple's search is **unverified**
  (one practitioner guide only); spend no characters on prefixed forms.
- Apple counts words in name and subtitle; repeating them in keywords wastes space.
- **No competitor names** (2.3.7: no trademarked terms or popular app names in
  metadata) — so not "קלוריה" (also Kaloria's brand), CalBuddy, MyFitnessPal, Yazio.
- English: whether the Israeli storefront also indexes an English (U.S.)
  localization is **unverified**. The app is Hebrew-only, so an English localization
  would only be for keywords (calories, workout, gym…) — **me** to decide; not drafted.
- Not used, on purpose: "AI", "צילום" (no photo logging in v1), "כשר" (no kosher
  feature), "מים" (water is off), "ויטמינים" (Pro, off), any weight-loss promise.

## Name, subtitle and keywords — **Option A chosen (2026-12-13)**

Lengths checked by script (Apple counts characters; limits 30 / 30 / 100). Each
keyword field repeats no word of its own name/subtitle and has no spaces.

### Option A — **CHOSEN**: calories in the name, training in the subtitle

Calorie counting is the bigger, more crowded search (guess, not measured); the name
carries the most weight, and the subtitle tells what the others don't have.

| Field | Text | Chars |
|---|---|---|
| Name | WellnessX: ספירת קלוריות | 24 |
| Subtitle | תוכנית אימונים, ברקוד, שינה | 27 |

```
מחשבון,יומן,אכילה,דיאטה,תזונה,חלבון,מאקרו,תפריט,ארוחות,משקל,ירידה,חיטוב,מסה,כושר,חדר,סטים,שריר,בית
```
(98 characters)

### Option B — training first

For the "people who train" position; weaker on the big calorie searches.

| Field | Text | Chars |
|---|---|---|
| Name | WellnessX: תוכנית אימונים | 25 |
| Subtitle | ספירת קלוריות ויומן אכילה | 25 |

```
מחשבון,ברקוד,דיאטה,תזונה,חלבון,מאקרו,תפריט,ארוחות,משקל,ירידה,חיטוב,מסה,כושר,חדר,סטים,שינה,שריר,gym
```
(98 characters)

### Option C — keep today's name

Broad, but "תזונה, כושר ושינה" are less likely search words than "קלוריות".

| Field | Text | Chars |
|---|---|---|
| Name | WellnessX: תזונה, כושר ושינה | 28 |
| Subtitle | מחשבון קלוריות ותוכנית אימונים | 30 |

```
ספירת,יומן,אכילה,דיאטה,ברקוד,חלבון,מאקרו,תפריט,ארוחות,משקל,ירידה,חיטוב,מסה,חדר,סטים,שריר,בית,gym
```
(96 characters)

The name must be unique in the store; if taken, put the brand second
("ספירת קלוריות – WellnessX"). **me**

## Promotional text (170, can change without a review)

```
מתכננים את השבוע, רושמים ארוחה או סט בהקשה, ורואים את ההתקדמות – אוכל, אימונים ושינה במקום אחד. בלי חשבון, וכל הנתונים נשארים במכשיר שלכם.
```

## Description

Only features that ship on: nothing behind an off flag (Pro, water, label photo,
smart progression, deep insights, vitamins, theme editor) and nothing not merged yet
(name search in Open Food Facts L10, recipes L11, share card L12, rating prompt L9).

```
WellnessX היא אפליקציה בעברית למי שמתאמן ורוצה לשמור על התזונה: ספירת קלוריות, תוכנית אימונים ושינה – במקום אחד.

מתחילים בתוכנית
• עונים על כמה שאלות – מטרה, ציוד, ימי אימון ומה לא אוכלים – ומקבלים יעד יומי של קלוריות וחלבון ותוכנית אימונים לשבוע
• אפשר למלא גובה ומשקל מ-Apple Health

תזונה
• יומן אכילה עם קלוריות, חלבון, פחמימות ושומן מול היעד היומי
• סריקת ברקוד: מוצר ששמרתם נוסף מיד, מוצר חדש מגיע עם הערכים מהמאגר הפתוח Open Food Facts לבדיקה לפני השמירה
• הוספה מהירה של קלוריות בלי לחפש מזון
• העתקת ארוחה או יום שלם ליום אחר, ו"רשום שוב להיום"
• מאגר מזונות בעברית, מזונות משלכם ותבניות ארוחות

אימונים
• תוכנית לפי המטרה, הציוד, אורך האימון והפציעות שלכם – בחדר כושר או בבית, עם גומיות או משקל גוף
• רישום סטים, חזרות ומשקלים, עם מה שעשיתם בפעם הקודמת והצעה למשקל הבא
• החלפת תרגיל בתרגיל דומה שמתאים לציוד ולפציעות – רק להיום או גם בתוכנית
• טיימר מנוחה, גם על מסך הנעילה
• שיאים אישיים והתקדמות לכל תרגיל

שינה ומשקל
• רישום שינה ידני או בטיימר, איכות שינה ומשקל גוף

תובנות ויומן
• תובנות מהשבועות האחרונים: שיאים, חלבון חסר, ירידה בנפח האימונים, חוב שינה ועוד
• גרפים לשבוע, לחודש ולשנה
• לוח שבועי וחודשי של התוכנית ושל מה שנרשם בפועל
• סיכום שבועי במוצאי שבת

תזכורות
• תזכורות לארוחות, לאימונים ולשינה, עם כפתורים – "אכלתי", "דלג", "נודניק"
• מצב שבת: בלי תזכורות מכניסת השבת ועד צאתה
• ווידג'טים למסך הבית ולמסך הנעילה

Apple Health
• קורא צעדים, דופק, שינה, משקל ואימונים
• שומר בחזרה אימונים, משקל ושינה
• רק באישורכם, ואפשר לבטל בכל רגע

פרטיות
• בלי חשבון, בלי פרסומות, בלי מעקב
• כל הנתונים נשמרים במכשיר שלכם בלבד
• בסריקת ברקוד נשלח רק מספר הברקוד, כדי למצוא את המוצר
• גיבוי לקובץ ומחיקה מלאה בהקשה

האפליקציה נועדה למעקב כללי אחרי אורח חיים בריא ואינה ייעוץ רפואי.
```

### Claims check

Checked against `docs/CHANGELOG.md`, `ReleaseScope` and the UI strings on 2026-12-13.
Not checked on a device.

| Claim | Status |
|---|---|
| Onboarding → daily kcal / protein target + week's plan; "Fill from Apple Health" | Changelog 2026-12-12 |
| Barcode via Open Food Facts, only the number sent; found online → review in editor | Changelog + UI strings |
| Quick add (calories, macros optional) | `QuickAddForm`, string `quickAdd` |
| Copy a meal / day; "רשום שוב להיום" | Changelog + strings `copyDayTo`, `logAgain` |
| Home plans with bands / bodyweight; session length; injuries | Changelog 2026-12-13 / 12-12 |
| Swap exercise, today only or also in the plan | String `swapAlsoInPlan` |
| Rest timer on the lock screen | Live Activity (`APP_FEATURES.md`) |
| Insights list (records, protein, volume drop, sleep debt) | `APP_FEATURES.md` §2 — basic insights, not the Pro deep insights |
| Weekly summary Saturday night | Changelog; on by default |
| Shabbat mode | Changelog; **off by default** — the user turns it on |
| Reminder buttons "אכלתי / דלג / נודניק" | UI strings: "אכלתי", "דלגו היום", "נודניק 10 דק׳" |
| Widgets for home and lock screen | `APP_FEATURES.md` §9 |
| Apple Health reads / writes | Read types found in code (steps, heart rate, resting HR, weight, sleep, workouts, active energy, exercise minutes); writes not re-checked |
| "No tracking, no ads" | True today (no SDKs); recheck if analytics is ever added |
| Dropped from the old text: "ובשעון" (rest timer on the Watch) and "Apple Watch" for reminder buttons | **Unverified** — mirrored notifications and Live Activities may show on the Watch, but nobody has tested it; add back only after a check |

## URLs (**me** — after publishing `site/`)

| Field | Page |
|---|---|
| Support URL | `site/index.html` |
| Privacy policy URL | `site/privacy.html` |
| Marketing URL (optional) | `site/index.html` |

## Category and rating

- Primary category: **Health & Fitness**. Secondary: **Food & Drink** (optional).
- Age rating questionnaire: answer "none" to every content question → expected **4+**.
- Regulatory status (Health & Fitness): **not a medical device**.

## App privacy (questionnaire answers)

- "Do you or your third-party partners collect data from this app?" → **No.**
  Collection in Apple's sense means data leaves the device and is kept. The one thing
  that leaves it is a scanned **barcode number** (Epic Q), sent to Open Food Facts to
  look the product up: it is not linked to the user, identifies no one, carries no
  device id or cookie, and is not used for tracking — product lookup data, not user
  data. Health data read from Apple Health and kept on the device is not "collected".
- The camera is used only to read barcodes (`NSCameraUsageDescription`); no image is
  stored or sent.
- If iCloud sync (Epic P) ships later, revisit this before that release.

## Export compliance

Uses only Apple's encryption → "None of the algorithms mentioned above"; Info.plist
already has `ITSAppUsesNonExemptEncryption = NO`.

## EU trader status (**me**)

Distribute in **Israel only** for v1 → declare **not a trader**.

## Notes for App Review (English) — L8

Paste into App Store Connect → App Review Information → Notes (limit 4,000 chars).
Leave "Sign-in required" **unchecked**. Re-read before each submission: if L10 (food
name search) has shipped, swap in the "pending" line below.

```
NO LOGIN
No account or sign-in exists. On first launch a short onboarding asks for goal, body
data, equipment and training days; any answers work, and the optional steps can be
skipped. It ends with a daily calorie/protein target and a weekly plan.

DATA STAYS ON THE DEVICE
All user data is stored only on the iPhone. There is no server of ours, no analytics,
no ads and no tracking SDK. Settings -> Backup exports a file the user keeps;
"Delete all my data" there erases everything.

THE ONLY NETWORK CALL
Barcode lookup in Open Food Facts (world.openfoodfacts.org), a free public food
database. When the user scans a barcode that is not saved on the phone yet, only the
barcode number is sent, to fetch the product's name and nutrition values; the user
checks them before saving. No user data, device id or cookie is sent. The camera is
used only for this scan and no image is stored or sent. With no connection, the user
types the values from the label.

APPLE HEALTH (optional)
Asked only when the user taps "מילוי מ-Apple Health" in onboarding or connects in
Settings (gear icon on the Home tab) -> Apple Health -> "חיבור ל-Apple Health".
Reads: steps, active energy, exercise minutes, heart rate, resting heart rate, body
weight, sleep and workouts - to show them next to the user's logs and compute
targets. Writes: workouts, body weight and sleep the user logs. Health data never
leaves the device and is never used for advertising or marketing.

LANGUAGE
The interface is Hebrew only (right-to-left), so the tab bar starts on the right.
Tabs, right to left: בית (Home), ארוחות (Meals), אימונים (Workouts), שינה (Sleep).
Each tab has a floating "+" button for adding things.

MAIN FEATURES IN 3 TAPS OR FEWER
- Log food: Meals -> "+" -> "ארוחה מהירה" (quick meal) -> "הוסף מזון" (add food).
- Scan a barcode: in "הוסף מזון", tap "סריקת ברקוד".
- Start a workout: Workouts -> "התחלה" (start) next to today's workout under
  "אימוני היום", or "+" -> "אימון מהיר" (quick workout) on a rest day.
  Swap an exercise: in the workout, "החלפת תרגיל" on the exercise card (before its
  first set is logged).
- Log sleep: Sleep -> "+".
- Calendar / charts and insights: Home -> calendar or chart icon at the top.
- Settings (Apple Health, reminders, Shabbat mode, privacy policy): Home -> gear icon.

NO MEDICAL CLAIMS
This is a general fitness, nutrition and sleep tracker. It does not diagnose, treat
or prevent any disease, is not a medical device, and says so in the app and in the
store text. Targets use standard formulas (BMR/TDEE); no fat-loss plan is offered
under age 18 or at BMI under 18.5.

The privacy policy and accessibility statement are also inside the app:
Settings -> "מדיניות פרטיות" / "הצהרת נגישות".
```

Pending line (use only once L10, food search by name, ships):

```
Open Food Facts is also used for food search by name when the built-in list has no
match: only the typed search text is sent.
```

Things to confirm before pasting (**me** or a device check):
- The tap paths: labels and buttons are read from the code (`MealsScreen`,
  `FoodSelectorSheet`, `WorkoutsScreen`, `WorkoutSessionScreen`), not re-tested on a
  device. Today's workout appears only on a scheduled day; the quick-workout line
  covers rest days.
- Open Food Facts host `world.openfoodfacts.org` is the one the code calls (checked).
- If the Pro subscription is ever switched on, add IAP review steps (and a sandbox
  note) to this block.

## Screenshots — plan (L4)

6.9" set (1320 × 2868), Hebrew, from the DEBUG screenshot tour
(`UITests/ScreenshotTourTests`: `--reset-state --demo-seed`, then `--tour <name>`) on
an iPhone Pro Max simulator. Apple shows the first 3 in search results, so they carry
the pitch: plan → food → training. Captions go on top of each shot (≤ 6 words).

| # | `--tour` name | Screen | Caption (Hebrew) |
|---|---|---|---|
| 1 | `dashboard` | Home: today's target, macros, workout, sleep | התזונה, האימונים והשינה – במקום אחד |
| 2 | `mealEdit` | A logged meal with foods and macros | יומן אכילה בעברית, בהקשה |
| 3 | `foodSelector` | Food picker with "סריקת ברקוד" on top | סורקים ברקוד ומוסיפים |
| 4 | `workoutSession` | A workout with sets, last time, swap button | רושמים סטים, רואים התקדמות |
| 5 | `workoutTemplateEdit` | A generated plan (split name, exercises) | תוכנית אימונים לפי הציוד שלכם |
| 6 | `analytics` | Insights card + charts | תובנות וגרפים לאורך זמן |
| 7 | `sleep` | Last night, 7-night average | שינה ומשקל, בלי מאמץ |
| 8 | `settingsNotifications` (the `-scrolled` shot, Shabbat section) | Reminders + Shabbat mode | מצב שבת: בלי תזכורות |

Reserve: `calendar` (week view) — "כל השבוע במבט אחד" — if one of 6–8 looks weak.

Notes:
- All captions are 3–5 words.
- 7 says "ומשקל": check the `sleep` shot shows body weight; if not, use
  "השינה שלכם, לילה אחרי לילה".
- Not in the tour, and the strongest first shot would be the onboarding
  "your plan is ready" summary — needs a `--tour` entry (code, out of scope here).
- No shot of anything behind an off flag (`labelScan`, `micronutrientsDay`,
  `settingsAdvancedTheme`) and none from `--all-features` runs.
- `barcodeScanner` is skipped: the simulator has no camera, so it shows the
  type-the-number fallback.
- Use the demo seed's Hebrew content; check RTL and that no English slips in.
- Captions and the frame design (background colour, font) are **me** to approve.
