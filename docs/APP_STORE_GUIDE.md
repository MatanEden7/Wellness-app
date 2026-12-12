# App Store guide — legal, Apple rules, tips

Researched 2026-12-12 for the first App Store release (Hebrew-only, Israel first).
Reference only; `docs/RELEASE.md` is the checklist. **Not legal advice** — the
Israeli-law parts come from law-firm summaries; check the official text or a lawyer
before relying on a threshold. Sources at the bottom.

**Owner:** **me** = you (account, money, legal, a decision); unmarked = Claude.

---

## 1. Apple's rules that hit this app

| Rule | What it means for us | Status | Owner |
|---|---|---|---|
| Privacy policy (5.1.1; required for any HealthKit app) | A public web page, linked in App Store Connect **and inside the app** (Settings). | Missing | **me** (host) + Claude (text, link) |
| Health data use (5.1.3) | Health data never for ads, marketing, data mining or sale; shared only with a party that gives the user a health/fitness service. | OK — nothing leaves the device | — |
| Health data in iCloud (5.1.3(ii)) | Quoted as "may not store personal health information in iCloud". Whether the private CloudKit database counts is **unclear** (open developer-forum question). **Affects Epic P (iCloud sync).** Ask App Review before switching it on. | Sync is off — fine for v1 | **me** (ask Apple) |
| HealthKit purpose shown | The Health use must be clear in the store text and in the app. | Usage strings exist (Hebrew) | Claude (store text) |
| App privacy label | App Store Connect questionnaire: health & fitness data, on device only, not linked, no tracking. | Not filled | **me** |
| Age rating | New questionnaire (4+/9+/13+/16+/18+). **New content descriptors due by 12 Jan 2027** for all apps. A health/fitness app with no user content → likely 4+. | Not filled | **me** |
| Regulatory status (new, spring 2026) | Health & Fitness apps can state their regulatory status per region. We are **not a medical device** (general wellness). | — | **me** |
| Export compliance | `ITSAppUsesNonExemptEncryption = false` is already in Info.plist (we use only Apple's own encryption: HTTPS, Data Protection). Answer "OS encryption only" — that avoids France's paperwork. | Done | — |
| Privacy manifest | `App/Resources/PrivacyInfo.xcprivacy` (+ widget) declares UserDefaults. Re-check if a new "required reason" API is added. | Done | Claude |
| Account deletion (5.1.1(v)) | Only for apps with accounts. We have none; "Delete all data" exists anyway. | N/A | — |
| In-app purchase | Any paid digital feature must use Apple's IAP. v1 is free → nothing to do. | N/A | — |

## 2. Legal outside Apple

| Topic | What applies | Action | Owner |
|---|---|---|---|
| **Israeli privacy law — Amendment 13** (in force 14 Aug 2025) | Health data is "data of particular sensitivity". A privacy notice must say: what is collected, why, whether giving it is required, what happens if refused, who the controller is + contact, who receives it. Data Security Regulations (2017) apply to nearly every app. Registration / DPO are for large or data-trading databases — not us while data stays on the phone. | Privacy policy in Hebrew covering those points; health-data consent is the Apple Health permission screen. | **me** (publish) + Claude (draft) |
| **Israeli accessibility law** (IS 5568 ≈ WCAG AA) | Business apps must be accessible and publish an **accessibility statement** with a contact. Small / new businesses get relief or can apply for a 3-year exemption. | VoiceOver labels exist (A11Y work); add an accessibility statement page + contact. Decide if you qualify for relief. | **me** (decide) + Claude (statement, audit) |
| **Medical-device line** | A wellness app is not a medical device **as long as it makes no disease claims** ("treats obesity", "diagnoses…"). The US FDA general-wellness policy (Jan 2026) draws the line on intended use; Israel's device regulator (AMAR) follows a similar idea (not verified). | Store text and in-app copy: fitness / nutrition / sleep tracking only, no medical claims; a short "not medical advice" line in About and the store text. | Claude (copy) + **me** (approve) |
| **EU Digital Services Act — trader status** | You must declare trader / non-trader even if not in the EU. A trader in the EU has **address, phone and email shown on the store page**. Non-EU distribution → not a trader. | v1: sell only in Israel (or outside the EU) → declare non-trader; no personal details published. Revisit before an EU launch (a business address avoids publishing your home). | **me** |
| Terms of use | Not required by Apple (its standard EULA applies by default). | Use Apple's standard EULA for v1. | — |
| Taxes / banking | Free app → no Paid Apps agreement, no bank or tax forms. Needed only if it ever charges. | — | **me** later |

## 3. Store page tips

- **Screenshots:** one set at **6.9" (1320 × 2868)**; Apple scales it down for smaller
  iPhones. PNG/JPEG, no transparency. Hebrew set first. Claude can make them with the
  DEBUG tour (`ScreenshotTourTests`) on an iPhone Pro Max simulator.
- **Text:** name (30 chars), subtitle (30), keywords (100, comma-separated, no spaces,
  don't repeat the name), description. Hebrew primary language.
- **Category:** Health & Fitness.
- **Support URL** and **privacy policy URL** must work on the review day — a simple
  free site is enough (GitHub Pages, Notion, Google Sites).
- **Bundle ID** can't change after the first upload: pick the final one first
  (today `com.matan.wellnessx123`).

## 4. Avoiding rejection (most common reasons)

1. **Crashes / unfinished features (2.1)** — the #1 reason. Test the Release build on
   the phone; no placeholder text, nothing that says "coming soon".
2. **Privacy (5.1.1)** — dead or inaccurate privacy-policy link, privacy label that
   doesn't match the app.
3. **Metadata (2.3)** — screenshots that don't match the app; claims the app can't back.
4. **Health permission** — ask for Apple Health only when the user connects it (we do),
   and explain why in the usage text (done).
5. **Review notes** — write a short note: no login needed, where Apple Health is
   connected, that data stays on the device, that the app is Hebrew.
6. **Rejections happen** (~1 in 4 submissions): read the note, fix, reply in Resolution
   Center; it is routine, not a strike.

## 5. Order of work

1. **me:** paid developer account → final bundle ID and name.
2. **Claude:** privacy policy + accessibility statement + "not medical advice" texts
   (Hebrew), in-app links, store description and keywords, screenshots, review notes.
3. **me:** publish the two pages; fill privacy label, age rating, trader status
   (non-trader, Israel), regulatory status (not a medical device).
4. **Both:** TestFlight for a week or two → submit.
5. **Before iCloud sync (Epic P):** ask App Review about 5.1.3(ii).

---

## Sources

Apple:
- [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
- [Health and fitness apps (HealthKit)](https://developer.apple.com/healthkit/)
- [HealthKit — protecting user privacy](https://developer.apple.com/documentation/healthkit/protecting-user-privacy)
- [App privacy details](https://developer.apple.com/es/support/app-privacy-on-the-app-store/)
- [Forum: 5.1.3(ii) and CloudKit](https://developer.apple.com/forums/thread/844150)
- [Forum: HealthKit storage/sharing for review](https://developer.apple.com/forums/thread/838022)
- [Updated age ratings](https://developer.apple.com/news/?id=ks775ehf)
- [Age rating requirement](https://developer.apple.com/support/upcoming-requirements/requirement-20260131a)
- [New age rating content descriptors](https://developer.apple.com/news/?id=yxkh08us)
- [EU DSA compliance info](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-compliance-information)
- [Export compliance overview](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance)
- [Export compliance documentation](https://developer.apple.com/help/app-store-connect/reference/export-compliance-documentation-for-encryption)
- [Screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications)

Israel:
- [IAPP — Amendment 13](https://iapp.org/news/a/israel-marks-a-new-era-in-privacy-law-amendment-13-ushers-in-sweeping-reform)
- [Privacy policy after Amendment 13 (Schwebel)](https://schwebel-law.com/en/writing/privacy-policy-cookies-israel)
- [Tech companies and Amendment 13 (Elyashiv)](https://elyashivlaw.co.il/en/article-privacy-regulations.html)
- [Amendment 13 overview (Safetica)](https://safetica.com/resources/guides/israel-s-amendment-13-what-the-new-data-protection-law-means-for-your-business)
- [W3C — Israel accessibility policy](https://www.w3.org/WAI/policies/israel)
- [Barnea — app accessibility regulations](https://barlaw.co.il/practice_areas/internet/client_updates/revision-regulations-requiring-websites-applications-accessible-people-disabilities/)
- [App accessibility exemption](https://user-a.co.il/legislation/app-accessibility-exemption-accessible-website-same-services)

Other:
- [FDA general wellness policy](https://fda.gov/regulatory-information/search-fda-guidance-documents/general-wellness-policy-low-risk-devices)
- [MacRumors — EU trader requirement](https://www.macrumors.com/2024/10/17/developers-eu-app-store-trader-requirements/)
- [Common rejection reasons 2026 (QAwerk)](https://qawerk.com/blog/app-store-rejection-reasons/)
- [RevenueCat — guide to rejections](https://www.revenuecat.com/blog/growth/the-ultimate-guide-to-app-store-rejections)
