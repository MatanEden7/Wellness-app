# Status

Snapshot only. Update when overall project status changes, not on every commit.
See `CLAUDE.md` for the doc-tracking rules and `.claude/commands/status.md` /
`big-status.md` / `my-status.md` for how to regenerate this.

Last updated: 2026-12-12 (branch `finish-credits-20261211-1641`)

## Current task

Branch **`finish-credits-20261211-1641`** (from `6`): Apple Health + Watch data, Watch
reminder actions and Smart Stack Live Activities, iCloud-ready store (sync parked), the
remaining test-suite issues fixed, and a screenshot-review fix pass. Hebrew-only release
scope. Nothing pushed or merged.

## Health

| Area | Status |
|---|---|
| `swift test` (`tools/test.sh fast`) | **All green, 0 known issues** |
| Release-mode suites (`tools/test.sh release`) | Green: persistence, stores, services built `-c release` |
| App + widget build | Clean (simulator and device) |
| Screenshot tour (XCUITest) | Run 2026-12-11: every page, sheet, add menu |
| Device | Installed on the iPhone 18 Pro Max |
| CI | Not run (nothing pushed) |

## Plan

`docs/ROADMAP.md` (rewritten 2026-12-12): Phase 0 consolidate → Phase 1 ready to launch
→ free v1.0 in Israel → learn → charge for new features → Watch app and trainer
platform (trainer pays per trainee, first one free).

## Needs you

- **Branch 6:** a manual pass, then decide when `6` (or `5.5`) merges to `main`.
- **FR-E** (two reset buttons) and **FR-G** (backup encryption / Face ID) in `docs/ISSUES.md`.
- **Paid Apple Developer account** to switch on iCloud sync (`docs/ICLOUD_SYNC.md`).
- **Apple Watch** paired, for the Watch app (ROADMAP P3) and to check reminder actions on the wrist.
- **Next tier, needs a decision:** barcode scanning with Open Food Facts (network).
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
