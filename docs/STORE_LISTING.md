# App Store listing — Hebrew (first release)

Copy-paste into App Store Connect. Limits are Apple's; counts checked 2026-12-12.
No medical claims anywhere (see `docs/APP_STORE_GUIDE.md` §2). **me** = needs you.

## Name and subtitle

| Field | Text | Limit |
|---|---|---|
| Name | WellnessX — תזונה, כושר ושינה | 30 |
| Subtitle | ארוחות, אימונים ושינה ביחד | 30 |

The name must be unique in the store; if taken, try "WellnessX: תזונה וכושר". **me**

## Keywords (100 characters, comma-separated, no spaces)

```
קלוריות,חלבון,דיאטה,תפריט,ארוחות,חדר כושר,סטים,משקל,שינה,תזונה,מאקרו,יומן אכילה,מעקב
```

## Promotional text (170, can change without a review)

```
מתכננים את השבוע, רושמים בהקשה, ורואים את ההתקדמות. כל הנתונים נשארים במכשיר שלך.
```

## Description

```
WellnessX עוזרת לנהל את ההרגלים היומיים — אוכל, אימונים ושינה — במקום אחד.

תזונה
• יומן ארוחות עם קלוריות, חלבון, פחמימות ושומן
• תפריט יומי ותבניות ארוחות לשימוש חוזר
• מאגר מזונות בעברית, ואפשרות להוסיף מזונות משלך

אימונים
• תוכניות אימון לפי המטרה והציוד שלך
• רישום סטים, חזרות ומשקלים, עם "בפעם הקודמת" והצעה למשקל הבא
• טיימר מנוחה, גם על מסך הנעילה ובשעון

שינה ומשקל
• רישום שינה, איכות ומשקל גוף
• מגמות ותובנות לאורך זמן

יומן ותזכורות
• לוח שבועי וחודשי של התוכנית ושל מה שנרשם בפועל
• תזכורות עם כפתורים — "אכלתי", "דלג", "נודניק" — שעובדים גם מה-Apple Watch

Apple Health
• קורא צעדים, דופק, שינה, משקל ואימונים מה-iPhone ומה-Apple Watch
• שומר בחזרה אימונים, משקל ושינה
• רק באישורך, ואפשר לבטל בכל רגע

פרטיות
• כל הנתונים נשמרים במכשיר שלך בלבד
• בלי חשבון, בלי פרסומות, בלי מעקב
• גיבוי ידני ומחיקה מלאה בהקשה

האפליקציה נועדה למעקב כללי אחרי אורח חיים בריא ואינה ייעוץ רפואי.
```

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
  Collection in Apple's sense means data leaves the device; nothing does. Health data
  read from Apple Health and kept on the device is not "collected".
- If the barcode lookup (Epic Q) or iCloud sync (Epic P) ships later, revisit this
  before that release.

## Export compliance

Uses only Apple's encryption → "None of the algorithms mentioned above"; Info.plist
already has `ITSAppUsesNonExemptEncryption = NO`.

## EU trader status (**me**)

Distribute in **Israel only** for v1 → declare **not a trader**.

## Notes for App Review (English)

```
No account or login is needed. The app opens to a short onboarding; any answers work.

All data stays on the device: there is no server, no analytics and no ads.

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
