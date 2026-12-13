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

## Name, subtitle and keywords — pick one option (**me**)

Lengths checked by script (Apple counts characters; limits 30 / 30 / 100). Each
keyword field repeats no word of its own name/subtitle and has no spaces.

### Option A — recommended: calories in the name, training in the subtitle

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

## Notes for App Review (English)

```
No account or login is needed. The app opens to a short onboarding; any answers work.

All user data stays on the device: there is no server, no analytics and no ads.
The only network call is the optional barcode lookup: when the user scans a food
barcode that is not saved yet, only the barcode number is sent to Open Food Facts
(openfoodfacts.org) to fetch the product's name and nutrition. The camera is used
only for that scan. In the simulator, Add food → Scan barcode falls back to typing
the number.

Apple Health is optional: Settings → Apple Health → Connect. The app reads steps,
active energy, exercise minutes, heart rate, resting heart rate, body weight, sleep
and workouts to show them and compute targets, and writes workouts, body weight and
sleep the user logs. Health data is never used for advertising and never leaves the
device.

The app is in Hebrew (right-to-left) for this first release.

Privacy policy and accessibility statement are also inside the app:
Settings → Privacy & legal.
```

## Screenshots

6.9" set (1320 × 2868), Hebrew, from the screenshot tour on an iPhone Pro Max
simulator: dashboard, meals, workout session, calendar, analytics, sleep. Claude makes
them on request.
