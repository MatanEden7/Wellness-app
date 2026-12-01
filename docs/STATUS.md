# Status

Snapshot only. Update when overall project status changes, not on every commit.
See `CLAUDE.md` for the doc-tracking rules and `.claude/commands/status.md` /
`big-status.md` / `my-status.md` for how to regenerate this.

Last updated: 2026-10-04 (branch `5.5`: test suite rebuilt, uncommitted)

## Current task

Branch **`5.5`** (from `trainer-platform`): the full-repo audit in `docs/DEBUG.md`, about
140 findings, is fixed except the rows listed under "Resolution status" there. Nothing is
merged to `main` yet, and no push has been made.

## Health

| Area | Status |
|---|---|
| `swift test` | **902 green**, 4 known issues (TS-1…TS-4), ~15 s, no simulator, no network. Coverage gate and UTC+14 / UTC−8 runs pass |
| App + widget + UITests build | Clean, **0 warnings** |
| E2E (XCUITest, 7 tests) | Not re-run since the fixes. Runs nightly in CI once pushed |
| CI | `.github/workflows/swift.yml`: tests + coverage gate + two extra time zones, unsigned build on push/PR. Not yet run in this form (nothing pushed) |
| Localization | 1,320 keys × en/he (plural rules for counts); the localization tests now actually scan call sites |
| Simulator | Fixed build installed with demo data; manual pass pending |
| Trainer backend | Not started, blocked on credentials |

## Needs you

- **Test-suite rebuild:** review and commit (nothing is committed), and a go-ahead to run the
  simulator for the solo-loop E2E tests (ROADMAP E3).

- **Manual pass on the simulator.** The checklist is in the 5.5 session entry in
  `docs/SESSION.md`. The E2E suite also needs a run (it resets the simulator's app data).
- **Merge plan:** when `5.5` goes to `main`. `main`/`rc` stop at 2026-08-21.
- **Disk cleanup:** about 34 GB of Flutter caches and untracked folders. Commands are in
  `docs/DEBUG.md` → REPO-3.
- **Product decisions:**
  - whether the trainer path ships in Release and who owns the `wellness.app` QR domain;
  - the primary dashboard metric;
  - imperial units;
  - ISSUES #14.
- **Device and translation:**
  - ISSUES #9 (sleep device check);
  - a native Hebrew review of Claude-written strings;
  - trainer chart scrub/tap check (TR-10).
- **Trainer platform:** a Supabase project, an Apple Sign in key, an APNs `.p8`, and two
  open confirmations in §1 of `docs/TRAINER_PLATFORM_PLAN.md`.
- **App Store:** a paid developer account, a privacy policy URL, the privacy label, and
  the age rating (`docs/RELEASE.md`).

## Shape of the codebase

Nine SPM modules (see `docs/REPO_GUIDE.md`), app and widget targets, and an E2E target.
iPhone only, iOS 18+. Flutter history is on the `flutter` branch; superseded docs are in
`docs/archive/`.
