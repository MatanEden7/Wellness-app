# Status

Snapshot only — update when overall project status changes, not on every commit.
See `CLAUDE.md` for the doc-tracking rules and `.claude/commands/status.md` /
`big-status.md` / `my-status.md` for how to regenerate this.

Last updated: 2026-09-04 (trainer platform groundwork)

## Current task

Branch `trainer-platform`: **trainer/trainee coaching platform, groundwork done.**

Planned in `docs/TRAINER_PLATFORM_PLAN.md` (39 decisions, six review passes).
T1a — the local schema work sync depends on — has shipped, along with the sync
and trainer domain logic and a UI built against sample data.

Branch `main`/`rc` are untouched. `docs/ROADMAP.md` Epic O (onboarding rework)
is planned but not started, and ships to `main` independently of this branch.

## Health

| Area | Status |
|---|---|
| Fast tests (`swift test`) | **265 green**, no simulator, no network |
| SPM build | Clean |
| Xcode build + install | Clean on iPhone 17 simulator |
| Localization | 1,207 keys × en/he; Hebrew-quality test now fails on any untranslated string |
| Trainer platform backend | **Not started — blocked on credentials** |

## Blocked, needs you

- **A Supabase project** (URL + anon key), an **Apple Sign in** key, and an
  **APNs `.p8`**. Everything from T1b onward is gated on these: transport, auth,
  RLS, push, and therefore real linking.
- **Two open confirmations** in §1 of the plan: whether a scheduled change is
  staged rather than applied early, and whether to accept no quiet-hours clamp.
- **Hebrew copy** for 61 new keys is Claude-written, not translator-verified.

## What shipped

| Phase | Commit | Content |
|---|---|---|
| 1 Skeleton | SPM package + Xcode project + app shell |
| 2 Models + Persistence | Value types, SwiftData @Model, store protocols |
| 3 Domain | Nutrition math, setup engine, all generators |
| 4 Persistence | SwiftDataStore actor, container factory |
| 5 Services | Backup, preferences, notifications, demo seed |
| 5b Design + Stores | @Observable stores, walking skeleton |
| 6 Screens | All real screens wired to stores |
| 7 Widgets | 9 widgets, 2 Live Activities, 4 App Intents |
| 8 Localization | 915-key String Catalog, L10n helper, parity tests |
| 9 Cutover | Flutter deletion, docs rewrite |

## Open for me

- Hebrew translation review (Claude-written, not translator-verified)
- Week of daily use on Swift build with real data before final sign-off
