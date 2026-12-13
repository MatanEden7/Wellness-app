# Release Checklist

Background for every legal / store item below (Apple rules, Israeli privacy and
accessibility law, EU trader status, tips): `docs/APP_STORE_GUIDE.md`.

For the native Swift app (`WellnessApp.xcodeproj`). `/release` walks this file and
verifies each item against the repo. The Flutter-era checklist is archived in
`docs/archive/RELEASE_FLUTTER.md`.

Owner: blank = Claude can verify/fix it · **me** = needs you (account, credential,
device, legal).

## 1. Build & versioning

| Item | How to check | Owner |
|---|---|---|
| `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` set on app **and** widget targets; both Info.plists use `$(MARKETING_VERSION)` / `$(CURRENT_PROJECT_VERSION)` | `grep MARKETING_VERSION WellnessApp.xcodeproj/project.pbxproj` | |
| Build number bumped for this upload | App Store Connect rejects a reused build number | |
| Zero build warnings | `xcodebuild … build 2>&1 \| grep -c warning:` | |
| `swift test` green, E2E green | see `docs/TESTING.md` | |
| Release-mode suites green (BR-3: SwiftData traps that only happen under `-O`) | `tools/test.sh release` | |
| iPhone-only (`TARGETED_DEVICE_FAMILY = 1`), portrait | pbxproj / Info.plist | |

Archive:

```bash
xcodebuild -project WellnessApp.xcodeproj -scheme WellnessApp \
  -configuration Release -destination 'generic/platform=iOS' \
  -archivePath build/Wellness.xcarchive archive
```

## 2. Capabilities & entitlements

| Item | Owner |
|---|---|
| App Group `group.com.matan.wellnessx123` on **both** the app and the widget extension (widgets read the snapshot through it) | |
| `NSSupportsLiveActivities = YES` in the app Info.plist | |
| `BGTaskSchedulerPermittedIdentifiers` contains `com.matan.wellnessx123.refresh`, and `UIBackgroundModes` contains `fetch` | |
| URL scheme registered for widget deep links | |
| No `.timeSensitive` notifications unless the Time Sensitive entitlement is added | |
| Bundle ID and signing team (`R6NSBVKVXV`) final | **me** |

## 3. Privacy & compliance

| Item | Owner |
|---|---|
| `PrivacyInfo.xcprivacy` in the app target: UserDefaults required-reason API (CA92.1, 1C8F.1), tracking = false | |
| `ITSAppUsesNonExemptEncryption = NO` | |
| App Store privacy "nutrition label" filled in: health & fitness data, stored on device only, not linked, not used for tracking | **me** |
| Fill `LegalInfo` (owner name, contact email) in `LegalDocumentScreen.swift`, run `python3 tools/build_legal_site.py`, publish `site/` (e.g. GitHub Pages), set `LegalInfo.privacyURL` / `accessibilityURL` | **me** (name, email, hosting) |
| Privacy policy URL + support URL in App Store Connect (`site/privacy.html`, `site/index.html`) | **me** |
| Store texts from `docs/STORE_LISTING.md` pasted into App Store Connect | **me** |
| Accessibility audit (`AccessibilityAuditTests`) re-run; A11Y-20 leftovers reviewed | |
| Health disclaimer in onboarding (not medical advice). Minors get no deficit; underweight users can't pick fat loss (PROD-1/2) | |
| Age rating questionnaire answered (health/fitness content, 13+) | **me** |
| Backup export warns that the file is not encrypted | |
| Account deletion in-app, before any trainer-platform build that creates accounts ships | **me** (backend) |

## 4. Content & localization

| Item | Owner |
|---|---|
| Every String Catalog key translated en + he; the localization tests are green | |
| Hebrew copy reviewed by a native speaker (Claude-written strings are not translator-verified) | **me** |
| Screenshots in Hebrew and English for App Store Connect | **me** |

## 5. Devices & signing

| | |
|---|---|
| Main device | Matan Eden, iPhone 15 Pro, iOS 18.7.2 (the deployment target is iOS 18 for this phone) |
| Second device | ShaiOkev, iOS 27.0. Needs an Xcode whose SDK is at least iOS 27 before it can be a run destination or be added to the profile |
| Signing | automatic, team `R6NSBVKVXV` |

A free/personal team signs builds for **7 days**. A paid Apple Developer Program
membership ($99/yr) gives year-long profiles, up to 100 devices, TestFlight, and App
Store distribution. It is required to ship. **me**

Install on the phone:

```bash
xcodebuild -project WellnessApp.xcodeproj -scheme WellnessApp \
  -configuration Release -destination 'id=00008130-000C64400E20001C' build
xcrun devicectl device install app --device 00008130-000C64400E20001C \
  <DerivedData>/Build/Products/Release-iphoneos/Wellness.app
```

## 6. New SDK adoption (when a new iOS / Xcode lands)

1. Build with warnings-as-errors once to surface new deprecations and concurrency diagnostics.
2. Raise `IPHONEOS_DEPLOYMENT_TARGET` only deliberately. It is iOS 18 because the main test phone runs 18.7.
3. Re-run the E2E suite on the new simulator runtime.
4. Re-check the privacy manifest against Apple's current required-reason API list.
