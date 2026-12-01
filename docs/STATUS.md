# Status

Snapshot only. Update when overall project status changes, not on every commit.
See `CLAUDE.md` for the doc-tracking rules and `.claude/commands/status.md` /
`big-status.md` / `my-status.md` for how to regenerate this.

Last updated: 2026-12-01 (branch `6`)

## Current task

Branch **`6`** (from `5.5`): the solo app. Coaching removed (kept on `5.5`); insights,
adaptive calorie target, last-time / next-weight hints, recent foods and "Log again", and
the FR/TS fixes are in. Ready for a manual test pass. Nothing pushed or merged.

## Health

| Area | Status |
|---|---|
| `swift test` | **805 green**, 1 known issue (TS-4), ~10 s |
| App + widget + UITests build | Clean, **0 warnings** |
| E2E (XCUITest) | Trimmed to the solo paths (2 tests); not run |
| CI | Not run (nothing pushed) |
| Simulator | Not installed this session (none booted) |

## Needs you

- **Branch 6:** a manual pass, then decide when `6` (or `5.5`) merges to `main`.
- **FR-E** (two reset buttons) and **FR-G** (backup encryption / Face ID) in `docs/ISSUES.md`.
- **Next tier, needs a decision:** barcode scanning with Open Food Facts (network), HealthKit
  (sleep, weight, steps), iCloud backup (CloudKit entitlement).
- **E2E run** (it resets the simulator's app data). `main`/`rc` stop at 2026-08-21.
- **Disk cleanup:** about 34 GB of Flutter caches and untracked folders. Commands are in
  `docs/DEBUG.md` → REPO-3.
- **Product decisions:**
  - the primary dashboard metric;
  - imperial units;
  - ISSUES #14.
- **Device and translation:**
  - ISSUES #9 (sleep device check);
  - a native Hebrew review of Claude-written strings (including branch 6's new ones).
- **Trainer platform** (on `5.5`, not `6`): a Supabase project, an Apple Sign in key, an
  APNs `.p8`, and two open confirmations in §1 of `docs/TRAINER_PLATFORM_PLAN.md`.
- **App Store:** a paid developer account, a privacy policy URL, the privacy label, and
  the age rating (`docs/RELEASE.md`).

## Shape of the codebase

Eight SPM modules (see `docs/REPO_GUIDE.md`), app and widget targets, and an E2E target.
iPhone only, iOS 18+. Flutter history is on the `flutter` branch; superseded docs are in
`docs/archive/`.
