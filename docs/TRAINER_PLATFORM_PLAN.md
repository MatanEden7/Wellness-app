# Trainer Platform — Implementation Plan

**Branch:** `trainer-platform` (branch from `main`, not from `rc`).
**Status:** planned 2026-09-04, reviewed across six passes, **T1a shipped**.
Branch `trainer-platform` exists; T1b onward is blocked on a Supabase project.
**Platform:** iOS only (D25).

Decisions below were made by the user in session across seven rounds. Do not
re-litigate them, and do not silently substitute a "simpler" option.

This is a **different product from the one `docs/ROADMAP.md` governs.** That plan's
scope discipline — "local-first, no cloud sync, same feature set" — is explicitly
suspended here. Nothing in this document should be merged to `main` or `rc` until it
is a deliberate product decision to ship a connected app.

---

## 0. What we are building

Today's app is a **fully local-first single-user tracker**: SwiftData on device, zero
networking (`grep -rn "URLSession\|CloudKit\|Firebase" Sources App` returns nothing),
JSON export the only way data leaves the phone.

This epic turns it into a **coaching platform** where a trainer manages 100+ trainees:
sees their data, edits their plans, is notified, talks to them, and can tell which
clients are progressing. Solo use survives untouched and requires no account.

The single most important architectural fact making this tractable: **the app already
talks to its data through store protocols** (`any FoodStore`, `any MealTemplateStore`,
`any ScheduledEventStore`, …) injected at the root. A trainer viewing a client is
therefore *the same screens* bound to a different store implementation. No screen is
rewritten for the trainer; the roster is the only genuinely new surface.

---

## 1. Decisions locked

| # | Decision | Choice |
|---|---|---|
| D1 | Backend | **Supabase** — Postgres + RLS + Realtime + Auth |
| D2 | Packaging | **One app**, role is a property of a relationship, not a signup |
| D3 | Remote edit | Trainer edits trainee data **directly** through the app's own screens |
| D4 | Solo mode | **Stays.** No account required; linking is opt-in |
| D5 | Permissions | Three **presets** — Viewer / Coach / Manager |
| D6 | Trainee overrides | **None.** The preset offered at invite is the whole contract |
| D7 | Invites | **Link + short code**, and **QR**. No email invites, no trainee-initiated requests |
| D8 | Change authority | Trainer marks each change **mandatory or optional** |
| D9 | Delivery timing | Trainer picks the **exact delivery time** (or sends now) |
| D10 | Trainee recourse | **Chat** with the trainer; ultimate exit is **leaving the plan** → self-trainee |
| D11 | Auth | **Sign in with Apple** + **email magic link** |
| D12 | Sync scope | **Full mirror** of user data (catalogs excluded — see D26) |
| D13 | Conflicts | **Last write wins**, with a visible conflict note on both sides |
| D14 | Chat | 1:1 **text only**, **broadcast to all clients**, and **sharing a specific event or template** into a thread |
| D15 | Media | **None in-app.** A **"Continue on WhatsApp"** handoff covers photos and video |
| D16 | First link | Upload **everything after explicit confirmation**, with an option to upload **from a chosen date** |
| D17 | Analytics | **Roster triage + drill-down**, with **adherence and goal-trend shown separately** |
| D18 | Unlink | **Both parties choose** what they keep; trainer may **delete the plan they added**, leaving self-added content |
| D19 | Dual role | **Yes** — one account can coach and be coached |
| D20 | Scale target | **100+ trainees per trainer**, comfortably |
| D21 | Monetization | **The trainer pays, per trainee; the first trainee is free** (decided 2026-12-12, see §1a). Trainees and solo users never pay for the link. `subscriptions` + `seats` ship in the schema at T0, so billing is a check, not a migration |
| D22 | Onboarding | Epic O gains a **step 0: "Are you working with a coach?"** — coached trainees do profile steps then link; solo trainees get the full 13-step flow |
| D23 | Phone numbers | **Opt-in per user**, visible only to actively linked partners, revoked when the link ends. No number → no WhatsApp button |
| D24 | Safety | **Block + report + invite rate limits** |
| D25 | Platform | **iOS only**, stated explicitly; the legacy `android/` directory is deleted on this branch |
| D26 | Catalogs | Food/exercise catalogs are **excluded from the mirror** — seeded reference data with stable ids, identical on every device |
| D27 | Legal | **Terms + liability disclaimer** and **privacy policy + GDPR-style data rights**, both in scope |
| D28 | Concurrency | **One active trainer per trainee.** Accepting a new invite requires leaving the current plan first; enforced by a DB constraint, not UI |
| D29 | Post-unlink | Trainer keeps **aggregates only** — period coached, session counts, adherence. No raw meals, weights, sleep or chat |
| D30 | Preferences | **Split** — schedule preferences and nutrition goals sync and are Manager-writable; appearance, units, timeframe, content language and rest timer never leave the device |
| D31 | Coached seed | A coached trainee seeds the **catalog only** — no auto-generated templates, no schedule. The coach provides both |
| D32 | Backup restore | **Restore wins over tombstones** — importing a deleted row is an explicit undelete, reported in the import summary |
| D33 | Erasure | Deleting an account **anonymizes** the trainer's retained aggregates (name → "Former client"); the numbers survive, the identity does not |
| D34 | Provenance | **`origin` is permanent.** A trainee editing a coach-created row does not make it theirs; "remove the plan I added" takes it with the rest |
| D35 | Moderation | **`profiles.is_admin`** + an RLS policy; reports are reviewed through the Supabase dashboard, not in-app admin screens |
| D36 | Device wake-up | **Silent `content-available` push** triggers a background sync so local side effects run promptly, with a full sync on every foreground as backstop |
| D37 | Push localization | **APNs `loc-key`/`loc-args`** — the device renders from the app's String Catalog; the server holds no user-visible copy |
| D38 | Client cache | **Two containers** — the trainer's own store, plus one reusable "viewing" store holding exactly one client at a time, wiped on switch |
| D39 | Roster storage | `roster_summary` is a **real table** maintained incrementally by triggers, not a materialized view |

### Decisions I made, flagged for your confirmation

Two gaps the rounds didn't cover. I picked the least surprising behaviour with
rationale; overrule either before T4 starts.

- **A scheduled change is staged, not applied early.** When a trainer schedules a
  change for Sunday 20:00, the edit is written to `coach_changes` as *pending* and the
  trainee's data is untouched until then; a cron job applies it at `deliver_at`, at
  which point it flows through normal sync and fires the push. The alternative — write
  now, notify later — means the trainee's Monday workout silently differs from what
  their app showed them on Saturday. **Open: confirm.**
- **No quiet-hours protection on delivery.** You chose exact trainer-picked times with
  no clamp, so a 03:00 delivery is possible. iOS mitigates this natively: optional
  changes use the `.passive` interruption level so they land in the system's Scheduled
  Summary rather than breaking through Focus. The protection exists at the OS layer
  even though we're not building one. **Open: confirm you want no in-app clamp.**

---

## 1a. Pricing model (D21, decided 2026-12-12)

- **Who pays:** the trainer. Trainees link for free; solo use stays free.
- **What is counted:** trainees linked to the trainer. **The first one is free**, so a
  trainer can try the whole flow with one real client before paying.
- **Count active trainees only** (logged something in the last 30 days), so a trainer
  doesn't pay for clients who stopped coming. `seats` in `subscriptions` holds the
  paid-for number; the roster blocks a new link past it.
- **Tiers, not an exact per-head price.** App Store subscriptions have fixed prices,
  so per-trainee pricing becomes seat tiers, e.g. 1 free · up to 5 · up to 15 ·
  up to 40 · unlimited. Figures are **me** to set after trainer interviews; a first
  guess is ₪10–15 per active trainee per month, cheaper per head in bigger tiers.
- **Payment channel — open (me):** a subscription bought inside the iOS app must use
  Apple's in-app purchase (15% under the Small Business Program). Selling seats on a
  website instead needs a check against App Review guideline 3.1 before deciding.
  Guideline 3.1.3(d) lets the *training itself* (trainer ↔ trainee) be paid outside
  Apple, but not the app's software subscription.
- **Gate before T1b:** 10 trainer interviews; a no-server pilot (trainer builds plans,
  sends the backup file, trainee imports); 3+ trainers who say they will pay.
  `docs/ROADMAP.md` Phase 5.

## 2. Client architecture

Three new SPM modules in `Packages/WellnessKit`. `WellnessModels`, `WellnessDomain`,
and every existing screen stay as they are.

```
WellnessModels     (unchanged — value types are already Codable/Sendable)
WellnessPersistence(MIGRATED in T1a — see §2.5. SwiftDataStore stays the local
        │           truth, but gains sync metadata and soft deletes.)
        │
WellnessSync   ← NEW. Outbox, cursor, merge, tombstones, conflict notes,
        │        and the local side effects in §2.3.
WellnessCloud  ← NEW. Supabase transport: auth, REST/RPC, Realtime, push
        │        registration. No app logic.
WellnessTrainer← NEW. Roster, drill-down context, change composer, analytics
                 view models. Depends on the three above + WellnessUI.
```

### 2.1 How the trainer sees a client's screens

`RemoteDataStore` conforms to the **same store protocols** `SwiftDataStore` already
implements. **Where its cache lives is load-bearing, and the local store is
structurally single-user**, so this is specified rather than assumed:

| Fact about today's code | Consequence |
|---|---|
| `SDUserProfile` is a hardcoded singleton — `key = "profile"` is a literal, and both `profile()` and `saveProfile()` query `$0.key == "profile"` | a store can hold exactly **one** person's profile |
| `WellnessContainer.create()` builds a single unnamed `ModelConfiguration` | there is exactly **one** store file |
| No query in `SwiftDataStore` filters by owner | mixing two people in one container silently cross-contaminates |

**Two containers (D38):**

```
own store      the trainer's own data — untouched, exactly as today
viewing store  exactly ONE client at a time, wiped and refilled on switch
               same schema, same queries, same singleton profile
roster         served by the §8 RPC — never from cached rows
```

Each container still holds exactly one person, so **every existing query, the profile
singleton, and `hasProfile` keep working unmodified** — which is what preserves the
"no screen is rewritten" premise. The rejected alternative was one container with an
`owner_id` on every model: it touches every query in the app, breaks the profile
singleton, and one missed filter shows a client's meals to another client — the worst
bug this product could produce. Nothing about the roster requires 100 clients on disk.

An `ActiveContext` at the app root decides which store the environment publishes:

```swift
enum ActiveContext: Hashable {
    case selfUser                    // today's behaviour, SwiftDataStore
    case trainee(id: UUID)           // RemoteDataStore scoped to that trainee
}
```

Switching context rebuilds `AppStores` against the other store and reloads. Every
existing screen — meals, workouts, calendar, sleep, analytics — works unchanged. This
is why D2 (one app) and D3 (direct editing) are cheap.

**Write path when context is `.trainee`:** writes do not go straight to the mirror.
They are captured by the **change composer** (§6.2), because every trainer write must
carry `is_mandatory` and `deliver_at`. A trainer edit is never an anonymous row update.

**Staged writes need a read path, or the trainer's edits appear to vanish.** The store
protocols return `Void` (`func insertMeal(_ meal: Meal) async throws`), so every screen
writes and then re-reads from the store to refresh. If a change is staged until Sunday,
a plain re-read returns the trainee's *current* data and the trainer watches their own
edit disappear. `RemoteDataStore` therefore maintains a **pending-changes overlay**:
reads in `.trainee` context return mirror rows with the trainer's own undelivered
`coach_changes` applied on top, visibly marked as pending. The trainee's device applies
no such overlay — they see the plan as it stands until `deliver_at`. This is the single
subtlest piece of T4; get it wrong and the composer feels broken.

### 2.2 Offline and multi-device

Solo users are offline-only forever. Linked users keep SwiftData as the working set
and sync in the background; every screen keeps working with no connection. The outbox
retries with exponential backoff.

**A trainer with no connection sees the last synced roster, clearly marked stale, and
cannot compose changes** — staging an edit that can't be timestamped by the server
would break LWW.

**Multi-device is a first-class case, not an afterthought.** Full mirror means one
user on iPhone and iPad, and LWW applies between *their own* devices exactly as it
does between trainer and trainee. Every sync test runs a two-device scenario, not just
two-user.

### 2.3 Local side effects of sync — do not skip this

A coach change arrives through the sync path, **not** through the stores that own
local side effects today. Three of those must be re-triggered by the sync applier or
they silently rot:

- **Local notifications.** `CalendarStore` cancels and reschedules
  `NotificationScheduler` on add/update/delete
  (`Sources/WellnessStores/CalendarStore.swift`, the `scheduler?.cancelEvent` /
  `scheduleEvent` calls). A coach rescheduling Monday's workout via sync would leave
  the old reminder firing at the old time. The applier must run the same
  cancel/reschedule for every touched `ScheduledEvent`.
- **Widgets and Live Activities.** `Widgets/` contains Today, Week, NextUp, Streak and
  LockScreen widgets plus two Live Activities, all reading local data. Sync must call
  `WidgetCenter.shared.reloadAllTimelines()` after applying a batch, and a running
  Live Activity for a session the coach just changed must be updated or ended.
- **Derived preferences.** Coach changes to nutrition targets must write through to
  `Preferences.calorieGoal`/`proteinGoal`/`carbsGoal`/`fatGoal`, which the dashboard
  and widgets read directly — the same write `SetupCoordinator` does today.

### 2.4 Backup/export interaction

`BackupService` exports at version 1.4.0 and can import a full snapshot. Importing
while linked can resurrect tombstoned rows or fork ids. Rules:

- Import while linked is allowed, but every imported row is written as a **normal
  local edit** — new `updated_at`, flowing through the outbox — never as a raw
  overwrite of sync state.
- **A row matching a tombstone is restored, not skipped (D32).** Recovering something
  you deleted by accident is the main reason anyone restores a backup, so the import
  clears the tombstone and writes the row back with a fresh `updatedAt`, syncing
  everywhere as a deliberate undelete. The import summary reports the count
  separately — "412 rows restored, 18 of them previously deleted" — so a stale backup
  reviving old data is visible rather than silent.
- Export while linked is unchanged and stays local — it is the user's own data and one
  of the GDPR data-rights answers (§11).

### 2.5 Local schema prerequisites — milestone T1a

**The current SwiftData schema cannot support sync, and nothing else in this plan
works until it can.** Verified against `Sources/WellnessPersistence/`:

| Requirement | Today |
|---|---|
| `updatedAt` on every synced entity (D13 needs it for LWW) | **3 of 14** `@Model` classes have it — `SDFoodItem`, `SDMeal`, `SDMealTemplate` |
| `deletedAt` tombstone (§3.2 rows are never hard-deleted) | **0 of 14** |
| `serverSeq`, `origin` | **0 of 14** |
| Delete semantics | **Hard delete** — `modelContext.delete(sd)` in every `delete*` method |

**T1a** therefore contains, before a single byte crosses the network:

1. A **SwiftData migration adding `updatedAt`, `deletedAt`, `serverSeq` and `origin`
   to all 14 `@Model` classes**, with a versioned migration plan and a test that an
   existing on-device store upgrades without loss.
2. **Every `delete*` in `SwiftDataStore` becomes a soft delete** — set `deletedAt`,
   keep the row. Each of the ~16 delete methods, plus `deleteAllData` and
   `deleteAllScheduledEvents`.
3. **Every read path filters `deletedAt == nil`.** This is the dangerous part: a
   missed filter makes deleted meals reappear. The store protocols are the choke
   point, so the filter belongs there, once, not at call sites.
4. A **local purge job** dropping tombstones older than the sync horizon, so the
   store doesn't grow forever.
5. `updatedAt` must be set on **every** write, not only where a model happens to
   carry it today — otherwise LWW compares nulls.

This is invisible in a naive reading of "add sync" and is why it is broken out as its
own milestone. It also lands entirely in the local app, so it is fully covered by fast tests
with no Supabase involved — build it first.

### 2.6 Sync cursor design — do not use a bare sequence

`server_seq` from a Postgres sequence is assigned at **INSERT**, not at **COMMIT**. A
transaction that takes seq 100 and commits *after* one that took 101 becomes
permanently invisible to any client that already read past 101 — silent, permanent
data loss that looks like "some meals occasionally don't sync".

The cursor must be based on **commit visibility**, not insertion order. Either:

- track `pg_current_snapshot()` and pull rows whose `xmin` is no longer in-flight, or
- serialise assignment so a row is only visible with its sequence value after commit.

Whichever is chosen, T1b's test suite must include a **concurrent-writer test** where
a slow transaction commits out of order and the client still receives its row.

**Batches apply in dependency order, and never half-apply.** The mirror has four
parent/child pairs — `meals`/`meal_items`, `meal_templates`/`meal_template_items`,
`workout_templates`/`template_exercises`, `workout_sessions`/`session_sets`. A child
arriving before its parent is an orphan: a `meal_item` with no meal renders as a
phantom entry or fails outright. Rules:

- The applier sorts every batch **parents before children**, and tombstones
  **children before parents**.
- A batch applies in **one local transaction**. A failure rolls the whole batch back
  and the cursor does not advance — a partially applied batch is never committed.
- Orphans are still possible across batch boundaries when a parent is filtered out by
  `visible_from` (§3.1) while its child is not. The applier **drops children whose
  parent is not present**, rather than storing them, and the same rule is asserted in
  the RLS tests so a trainer never sees half a meal.

---

## 3. Data model (Postgres)

### 3.1 Identity, linking, billing

```sql
profiles(id uuid pk → auth.users, display_name text, handle text unique,
         avatar_url text,
         phone_e164 text,                  -- D23, opt-in, nullable
         phone_visible bool default true,  -- visible to active links only
         created_at timestamptz)

devices(id uuid pk, user_id uuid → profiles, apns_token text,
        environment text check (environment in ('sandbox','production')),
        locale text, tz text, last_seen_at timestamptz)

trainer_links(
  id uuid pk,
  trainer_id uuid → profiles,
  trainee_id uuid → profiles,
  preset text check (preset in ('viewer','coach','manager')),
  capabilities text[] not null,        -- frozen from preset at accept time
  status text check (status in ('pending','active','ended')),
  accepted_at timestamptz, ended_at timestamptz,
  ended_by uuid, trainee_data_choice text,   -- D29: the trainer has no choice
  visible_from date,                   -- D16, enforced in RLS (§3.4) not just at upload
  unique (trainer_id, trainee_id) where status <> 'ended'
)

-- D28: one active trainer per trainee, enforced by the database
create unique index one_active_trainer on trainer_links(trainee_id)
  where status = 'active';

invites(
  id uuid pk, trainer_id uuid → profiles,
  code text unique,                    -- 6 chars, Crockford base32, no I/L/O/U
  preset text, expires_at timestamptz, max_uses int default 1, used_count int,
  revoked_at timestamptz
)

-- D21: shipped at T0, unenforced. Adding billing later is a check, not a migration.
subscriptions(user_id uuid pk → profiles, tier text, seats int, status text,
              current_period_end timestamptz)
```

`capabilities` is frozen onto the link at accept time rather than derived from
`preset` on every read. If preset definitions change, existing links keep the terms
the trainee actually agreed to — the whole point of D6.

**`visible_from` is a visibility floor, not an upload filter.** D16's "upload from a
chosen date" cannot be implemented by uploading less: the mirror is keyed on
`owner_id`, so a trainee who linked to trainer A with "everything" and later links to
trainer B with "from January" already has every row on the server. If the date lived
only in the upload step, B would see all of it. The date is therefore stored per link
and **enforced inside the RLS policy** (§3.4), which is the only place it can be
honoured for every present and future link.

### 3.2 The mirror (D12, D26)

One table per synced entity, all sharing the same envelope:

```sql
owner_id    uuid not null → profiles     -- always the TRAINEE, never the trainer
id          text not null                -- the client's existing string id
server_seq  bigint not null    -- assigned on COMMIT, not INSERT. See §2.6 --
                               -- a bare nextval() here loses writes.
updated_at  timestamptz not null
deleted_at  timestamptz                  -- tombstone; rows are never hard-deleted
origin      text check (origin in ('self','coach'))       -- drives D18
created_by  uuid → profiles
payload     jsonb                        -- the Codable value type, verbatim
primary key (owner_id, id)
```

Tables: `meals`, `meal_items`, `meal_templates`, `meal_template_items`,
`workout_templates`, `template_exercises`, `workout_sessions`, `session_sets`,
`sleep_entries`, `body_weights`, `scheduled_events`, `user_profiles`,
`plan_settings`.

**Preferences are split, not mirrored wholesale (D30).** `Preferences` today holds
two unrelated kinds of thing, and syncing them together would let a Manager-preset
trainer change someone's app theme:

| | Syncs | Trainer-writable |
|---|---|---|
| Epic O `SchedulePreferences`, nutrition goals, sleep goal | yes, as `plan_settings` | Manager only (`write:targets`, `write:schedule_prefs`) |
| Appearance, units, timeframe, content language, rest timer, notification sound | **no — device-local forever** | never |

`content_language` staying local matters specifically: it is read at seed time to
freeze catalog content in one language, so syncing it across devices could flip the
language a device already seeded in.

**Catalogs are excluded (D26).** `Catalog.foods` and `Catalog.exercises` carry stable
ids — `toFoodItem`/`toExercise` pass the catalog `id` straight through, with no
`UUID()` anywhere — so every device seeds byte-identical rows. Mirroring 42 foods and
16 exercises per user would be pure storage waste that resolves to the same values.
**User-created or user-edited foods and exercises are a different matter and DO sync**,
in tables `custom_foods` / `custom_exercises` filtered on `isStarter == false`.

Storing the value type as `jsonb` rather than shredding it into columns is deliberate:
`WellnessModels` types are already `Codable`, the client is the only writer, and adding
a field to a struct must not require a migration on both sides. Analytics (§8) reads
through **generated columns and expression indexes** on the handful of fields it needs
(`(payload->>'scheduledAt')::timestamptz`, etc.), so jsonb costs nothing at query time.

`origin` is what makes D18's "trainer deletes the plan they added" possible without
guessing from titles.

### 3.3 Coach changes, chat, safety, audit

```sql
coach_changes(
  id uuid pk, link_id uuid → trainer_links,
  target_table text, target_id text,
  before jsonb, after jsonb,
  is_mandatory bool not null,            -- D8
  deliver_at timestamptz not null,       -- D9; = now() for send-now
  applied_at timestamptz, notified_at timestamptz,
  status text check (status in ('pending','applied','cancelled','superseded')),
  note text
)

-- Keyed on the PAIR, not the link: leaving a coach and later coming back creates a
-- new trainer_links row, and keying on link_id would split the history that the
-- rule below promises both parties keep. A thread outlives any single link.
chat_threads(id uuid pk, trainer_id uuid → profiles, trainee_id uuid → profiles,
             last_message_at timestamptz, unique (trainer_id, trainee_id))
chat_messages(                            -- D14: TEXT ONLY. No attachments table.
  id uuid pk, thread_id uuid, sender_id uuid, body text,
  kind text check (kind in ('text','shared_event','shared_template','broadcast')),
  ref_table text, ref_id text,           -- the shared event/template
  reply_to_change uuid → coach_changes,  -- D10: "request a change" threads back
  created_at timestamptz, read_at timestamptz
)
-- A broadcast is composed once and fans out into each 1:1 thread as a
-- chat_messages row with kind='broadcast' referencing the broadcast id. There is
-- no separate broadcast channel or inbox: the trainee sees it in the one place
-- they already read their coach's messages.
broadcasts(id uuid pk, trainer_id uuid, body text, sent_at timestamptz)
broadcast_recipients(broadcast_id uuid, link_id uuid, message_id uuid, read_at timestamptz)

-- Chat history after a link ends: BOTH parties keep read-only access to the
-- thread, and neither can post. It is a record of advice given about someone's
-- body and both sides may need it. Blocking is the exception - a block makes the
-- thread unreadable to the blocked party immediately. Deleting an account removes
-- that account's messages from the other side's view.

-- D24. Blocking is modelled HERE ONLY, never as a trainer_links status: it must
-- outlive the link (which ends) in order to refuse future invites.
blocks(blocker_id uuid, blocked_id uuid, created_at timestamptz,
       primary key (blocker_id, blocked_id))
reports(id uuid pk, reporter_id uuid, subject_id uuid,
        message_id uuid, reason text, created_at timestamptz,
        status text check (status in ('open','reviewed','actioned','dismissed')))

-- FKs are ON DELETE SET NULL, never cascade, and the display names are
-- denormalised alongside them. Cascading would let one party's account deletion
-- erase the OTHER party's record of what was done - which is the one thing a log
-- must survive. D33's anonymisation clears the names; the actions remain.
audit_log(id bigserial,
          actor_id uuid references profiles on delete set null,
          subject_id uuid references profiles on delete set null,
          actor_name text, subject_name text,   -- denormalised, cleared by D33
          action text, target_table text, target_id text,
          at timestamptz, meta jsonb)
```

`audit_log` is not optional. The product's premise is one person editing another
person's health plan; "who changed my Monday workout and when" must be answerable —
**which means the trainee is its primary reader**, not an operator. Policies:

```sql
-- the person the action was done TO can always read it; the actor can read
-- their own actions; admins can read everything.
create policy audit_read on audit_log for select using (
  subject_id = auth.uid() or actor_id = auth.uid() or (select is_admin())
);
-- nobody writes it from the client: inserts happen in triggers and RPCs only.
create policy audit_no_client_write on audit_log for insert with check (false);

-- D35: the only admin surface is the Supabase dashboard.
-- profiles gains: is_admin bool not null default false
create policy reports_read on reports for select using (
  reporter_id = auth.uid() or (select is_admin())
);
```

Without these two tables having explicit policies they are either fully exposed or
fully unreadable depending on the default — neither is what the product needs.

### 3.4 RLS — the actual security boundary

Every table is `enable row level security` with **no** permissive default. The client
holds an anon key and can do nothing these policies don't allow.

```sql
-- search_path is pinned. A security definer function without it is a privilege
-- escalation vector, and this function IS the security boundary.
create function has_capability(subject uuid, cap text, occurred_on date)
returns bool
language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from trainer_links l
    where l.trainer_id = auth.uid()
      and l.trainee_id = subject
      and l.status = 'active'
      and cap = any(l.capabilities)
      and (l.visible_from is null or occurred_on >= l.visible_from)  -- D16 floor
      and not exists (select 1 from blocks b
                      where (b.blocker_id = subject and b.blocked_id = auth.uid())
                         or (b.blocker_id = auth.uid() and b.blocked_id = subject))
  );
$$;

-- has_capability(...) is wrapped in a scalar subquery ON PURPOSE. Without it,
-- Postgres re-evaluates a stable security-definer function PER ROW, which is where
-- the 300ms roster budget dies at 100 trainees. See §3.6.
create policy meals_select on meals for select using (
  owner_id = auth.uid()
  or (select has_capability(owner_id, 'read:meals', occurred_on))
);
create policy meals_write on meals for update using (
  owner_id = auth.uid()
  or (select has_capability(owner_id, 'write:meals', occurred_on))
);
```

**The visibility floor is on `occurred_on`, never on `updated_at`.** `updated_at` is
sync metadata: a meal from 2024 edited last week carries last week's `updated_at` and
would sail straight past a January floor, while a current row untouched for months
would be hidden. Every mirror table therefore carries a **generated column**
`occurred_on date` derived from the entity's own date in the payload
(`scheduledAt`, `loggedAt`, `date`, …), indexed — the same expression indexes §3.2
already needs for analytics.

### 3.6 RLS performance is a design constraint, not a tuning step

Row-level security here is not free. `has_capability` is `security definer` and
`stable`, and a policy that calls it bare is re-evaluated **for every candidate row** —
the same well-known trap as an unwrapped `auth.uid()` in a Supabase policy. At
100 trainees × 12 months of history that is the difference between §8's 300 ms budget
and several seconds.

Rules, all enforced by tests:

- Every policy wraps capability checks in a scalar subquery, as above.
- `trainer_links` carries an index on `(trainer_id, trainee_id, status)` so the lookup
  inside the function is a single index probe.
- **T10's load test measures RLS overhead specifically** — the same query run as the
  owner and as a linked trainer, with the gap asserted against a budget. A regression
  here is invisible in a functional test and fatal in production.

### 3.5 The capability list is a single source of truth

RLS policies, the terms screen (§5), and the preset table all depend on exact
capability strings. There must be exactly one authoritative list — a Swift enum in
`WellnessModels` — with the SQL check constraint and the preset definitions
**generated from it**, and a test asserting the two sides agree. A capability that
exists in SQL but not in Swift is an invisible grant.

```
read:meals      write:meals       read:workouts   write:workouts
read:sleep      read:calendar     write:calendar  read:bodyweight
read:templates  write:templates   read:targets    write:targets
read:profile    write:profile     write:schedule_prefs
```

There is deliberately no `write:sleep`, no `write:bodyweight` and no `read:chat`: a
coach does not log another person's sleep or body weight, and chat access comes from
being a party to the thread, never from a capability.

`profiles.phone_e164` gets its own policy: readable only by `auth.uid()` and by users
holding an **active** link with that person, and only when `phone_visible` (D23).

Client-side capability checks exist only to grey out buttons. **The server is the
enforcement point**, and §10 requires a test per policy proving it.

---

## 4. Auth and identity (D11)

- Sign in with Apple via Supabase's Apple provider; email magic link as fallback.
- No passwords stored anywhere: no reset flow, no leak surface.
- `profiles` row created by a trigger on `auth.users` insert.
- **In-app account deletion is required by App Store Review** for any app with account
  creation. Ships in T0, not as an afterthought: deletes `auth.users`, cascades the
  mirror, and drops the user back to working solo mode with local data intact.
- **Deleting an account that holds active links** ends every one of them first,
  applying §9.2's disposition rules with the deleting party's choices defaulted to
  "discard my copy". A trainer deleting their account does not delete their clients'
  plans — coach-origin rows stay with the trainee, who is notified the link ended.
- **Deletion anonymizes retained aggregates (D33).** D29 lets former trainers keep
  `coaching_history` rows, which carry a display name. On account deletion every such
  row for that person has its identity stripped — name becomes "Former client", the
  `profiles` reference is nulled — while weeks coached, session counts and adherence
  survive. The trainer's business totals stay accurate and no identifiable record of a
  deleted person persists, which is what makes §11's erasure right real rather than
  nominal.
- Solo users never touch any of this. The auth module is not initialised until someone
  taps "Connect with a trainer".

---

## 5. Linking (D7, D24)

**Trainer side.** Creates an `invites` row carrying the proposed preset, rendered two
ways from one payload: a universal link `https://<domain>/i/<code>` and a QR of the
same URL. Codes are 6 characters of Crockford base32, single-use by default, expiring
in 7 days, and **`max_uses` is settable** — 1 for a personal invite, higher for a
QR poster on a gym wall, which is half the reason QR is supported at all.

**Rate limits, with their scope stated (D24):** 10 invite creations per hour **per
trainer account**; 5 wrong code attempts locks redemption for 15 minutes **per
authenticated account**, and a second counter caps attempts **per IP** so an attacker
cannot spread a search across throwaway accounts. Redemption requires an
authenticated session, so there is no unauthenticated attack surface on the code space
(32^6 ≈ 1.07 × 10⁹ with Crockford base32). A multi-use invite is rate-limited on
redemptions per hour as well, since it is the more attackable shape.

**Trainee side.** Tapping the link or scanning the QR opens a **terms screen** stating
plainly who is asking, which preset, and exactly what that preset can see and change —
enumerated from the actual capability list, not static copy. Accept is one button;
there is no negotiation (D6). Declining is silent — the trainer sees the invite unused,
not rejected.

Accepting creates `trainer_links` with `status='active'`, freezes `capabilities`, and
triggers the first-link upload (§9.1).

**Accepting while already linked is refused (D28).** The invite screen offers
"Leave your plan with <current trainer> first?" and routes through §9.2.

Note the two constraints in §3.1 do different jobs and leave a race between them: the
pair-unique index permits a *pending* invite from trainer B while A is active, and only
the `one_active_trainer` index stops the accept. Left alone, that surfaces to the
trainee as a raw constraint violation at the worst moment. **Accepting is therefore a
single transactional RPC** — re-check the active link, freeze capabilities, create the
row — returning a typed `already_linked` error the UI turns into the prompt above.
The database is the enforcement; the RPC is what makes the failure legible.

**A coached trainee seeds the catalog only (D31).** Epic O's `SetupService` runs
`seedCatalog()` and stops — no `seedTemplates()`, no `buildSchedule()` — so the coach
does not inherit machine-generated templates they didn't write. Both Epic O latches
(`did_generate_templates`, `did_generate_schedule`) are left `false`, so if the trainee
later leaves the plan they can generate their own from Settings → Plan exactly as a
solo user would.

**Presets (D5):**

| Preset | Read | Write |
|---|---|---|
| Viewer | meals, workouts, **templates**, sleep, calendar, body weight | — |
| Coach | + targets | workouts, meals, calendar, templates |
| Manager | everything | + nutrition targets, profile, schedule preferences |

**Viewer must include `read:templates`, and this is not cosmetic.** `WorkoutStore.load()`
calls `templateStore.allWorkoutTemplates()` unconditionally, and `WorkoutSession.templateId`
is **non-optional**. A Viewer without it gets an empty workouts screen and sessions
pointing at templates RLS won't return — the screen doesn't degrade, it breaks. Any
future preset that grants `read:workouts` must grant `read:templates` with it; §10
asserts the pairing so a new preset can't reintroduce the bug.

No preset can read chat it isn't part of, change the trainee's account, invite on
their behalf, see another trainer's links, or read a phone number when the link is not
active. Those are not capabilities that exist.

---

## 6. The trainer experience

### 6.1 Roster

One SQL call returns one row per trainee (§8), sorted so the people who need attention
are at the top. Never N+1 — 100 clients is one query and one screen. Pull-to-refresh,
realtime badge for new chat, search, filter by flag.

### 6.2 Change composer (D3, D8, D9)

Entering a client puts the app into `ActiveContext.trainee(id:)` — the real meals,
workouts and calendar screens, that client's data. Every edit is intercepted rather
than saved directly, accumulating into a **draft change set** reviewed before it goes
anywhere:

```
Changes for Maya L.                    3 edits
  Mon  Push Day → Upper Body A
  Wed  added: Romanian Deadlift 3×8
  Nutrition target 1,850 → 1,950 kcal

  Required by coach          [ on  ]     ← D8
  Deliver                    [ Sun 20:00 ]← D9
  Note   "New block starts Monday — …"

                              [ Send ]
```

Sending writes `coach_changes` rows with `status='pending'`. A pg_cron job applies
anything due each minute: writes the mirror row with `origin='coach'`, flips to
`applied`, and enqueues **two** pushes — the visible one, and a silent one (D36).

**The server cannot touch the device, and that gap has teeth.** §2.3's local side
effects — cancelling and rescheduling the local `UNNotificationRequest`, reloading
widget timelines, writing nutrition targets through to `Preferences` — run **on the
trainee's device, when it applies the synced batch**. Nothing else can run them. So a
change applied server-side at 20:00 leaves the *old* local reminder armed until the
device syncs; if the app hasn't been foregrounded, it fires at the old time. That is
precisely the bug §2.3 exists to prevent, reintroduced by the delivery mechanism.

The fix is a **silent `content-available` push sent alongside the visible one (D36)**.
iOS wakes the app in the background, `WellnessSync` pulls the batch, and the local
reminder is rescheduled before it can misfire. iOS throttles silent pushes and users
can disable Background App Refresh, so **a full sync on every foreground is the
required backstop** — the silent push makes it prompt, the foreground sync makes it
certain. Send-now is the same path with `deliver_at = now()`.

A pending change can be edited or cancelled until it applies. A second change to the
same target supersedes the first rather than queueing behind it.

**`deliver_at` is stored in UTC and composed in the trainee's timezone** (from
`devices.tz`), shown to the trainer as "Sun 20:00 — Maya's time". A coach in Tel Aviv
scheduling for a client in London means the client's 20:00, which is the only reading
that isn't a bug. §8's adherence day boundaries use the same rule.

### 6.3 What the trainee sees

Push (§7) → a change detail screen with before/after and the trainer's note.

- **Optional change:** `[ Accept ]` and `[ Undo ]`. Undo restores `before` as a normal
  self-origin write and notifies the trainer.
- **Mandatory change:** no Undo. Buttons are `[ OK ]` and **`[ Request a change ]`**,
  opening the chat thread with the change quoted (`reply_to_change`) — this is D10, and
  it must be one tap, not "go find the chat".
- Always available from the link screen: **`[ Leave this plan ]`** → §9.2, and
  **`[ Block ]`** → ends the link and refuses re-invite (D24). Nothing the trainer can
  do prevents either.

---

## 7. Notifications

APNs directly, no third-party push vendor: a Supabase **Edge Function** signs a JWT
with the APNs p8 key and posts to `api.push.apple.com`, driven by pg_cron over
`coach_changes` due and `chat_messages` unread. Device tokens live in `devices`.

Categories: `COACH_CHANGE`, `CHAT_MESSAGE`, `BROADCAST`, `LINK_INVITE`, `LINK_ENDED`.
`COACH_CHANGE` carries actions (View / Request a change) so it is actionable from the
lock screen — the app's existing notification-action handling already covers this
pattern and is fast-testable by injecting `NotificationResponse`.

Interruption level `.active` for mandatory changes, `.passive` for optional ones and
broadcasts, so the OS's Scheduled Summary absorbs the low-value ones.

**Every push carries `loc-key` and `loc-args`, never finished text (D37).** Bodies are
composed server-side, where the app's 915-key String Catalog cannot reach — so the
Edge Function sends a key and arguments and **iOS renders from the app's own
`Localizable.xcstrings`**. Hebrew stays with the rest of the Hebrew, the server holds
no user-visible copy, and `devices.locale` is needed only for diagnostics. Every new
push string is an ordinary catalog key and is covered by the existing parity tests.

### 7.1 Secrets — the keys that bypass everything

The security model in §3.4 assumes the client holds only the **anon key**. Two other
secrets exist and neither may ever reach a device:

| Secret | Lives in | Never |
|---|---|---|
| Supabase **`service_role`** key | Edge Function environment only | in the app, the repo, or any client build. **It bypasses every RLS policy in §3.4** — a leak makes the entire security boundary decorative |
| **APNs `.p8`** signing key | Edge Function secret store | committed; the file is `.gitignore`d and provisioned out of band |
| Apple Sign in / magic-link config | Supabase project settings | — |

Requirements: both secrets are rotatable without an app release (nothing about them is
compiled into the client); rotation is a documented step in §11's breach plan; and CI
holds only a **local** `supabase start` anon key, never production credentials. A
secret-scanning check runs on the branch — a `service_role` key in a client target is
the single worst outcome available in this design, and it is a two-line mistake.

**This is separate from the app's existing local notifications**, which continue to
drive event reminders. §2.3 covers keeping those correct when a coach change lands.

---

## 8. Analytics (D17, D20)

Two independent signals per client over a rolling window, never blended into one score:

- **Adherence** — assigned events completed ÷ assigned, split by workouts / meals /
  sleep logging, over 7 and 28 days.
- **Response** — trend of the goal metric against the goal direction: body-weight slope
  vs target, estimated 1RM change on main lifts, sleep average vs goal.

The pairing is the product insight, and the roster states it in words:

| adherence | response | verdict shown |
|---|---|---|
| high | improving | on track |
| **high** | **flat/worse** | **the plan needs changing, not the client** |
| low | any | conversation needed — they're not doing the work |
| falling | any | disengaging — reach out |

**`roster_summary` is an ordinary table, maintained incrementally by triggers (D39) —
explicitly NOT a materialized view.** When a client logs a meal or finishes a session,
a trigger recomputes **that client's single row**. Expression indexes on the jsonb
date/value paths keep the recompute cheap. **Budget: roster for 100 trainees in
< 300 ms p95, one query, no client-side aggregation.**

> **Why this is a table, written down so nobody "optimizes" it back into a matview.**
> Three separate problems disappear with this choice, and all three return if it is
> reverted:
>
> 1. **`REFRESH MATERIALIZED VIEW` is all-or-nothing.** With or without `CONCURRENTLY`
>    it rebuilds the entire view — there is no per-row refresh. Recomputing 100 clients
>    every time one logs a meal is a self-inflicted load problem.
> 2. **Postgres does not support RLS on materialized views**, and a matview is populated
>    **as its owner**, so RLS on the underlying mirror tables would not apply at refresh
>    time either. A matview here would be one unprotected relation holding every
>    trainer's entire roster with adherence and body-trend data — and anything in the
>    exposed schema is reachable through PostgREST by default. As a real table it takes
>    an ordinary policy: `trainer_id = auth.uid()`.
> 3. **Realtime cannot watch a matview** (no replica identity, not in the publication).
>    As a table, trainers subscribe to their own rows directly.
>
> §10 still asserts a trainer reads **only** their own roster rows — the policy is
> ordinary, but it is the policy protecting every client list in the system.

**All day-boundary maths uses the trainee's timezone**, not the trainer's and not UTC —
otherwise a client in another timezone shows phantom missed days. Same rule as §6.2's
`deliver_at`.

Drill-down reuses the existing `AnalyticsScreen` unchanged via `ActiveContext`.

---

## 9. Data lifecycle

### 9.1 First link (D16)

**Every local row is stamped with the new `owner_id` first.** A solo store has no
owner concept at all — nothing in `SwiftDataStore` carries one — so linking begins by
assigning the freshly created account id to every existing row as a local migration,
before a single row is uploaded. It runs once, is idempotent, and is the same code path
T1a's migration establishes.

A confirmation screen itemising exactly what will be uploaded, with a **date picker to
upload from a chosen date forward** instead of everything. The choice is recorded on
the link row as `visible_from` (§3.1) and is the consent record. Note it is enforced
as a *visibility floor in RLS*, not by uploading less — see §3.1 for why. Upload runs in the background
with visible progress and is resumable; the app stays usable throughout.

### 9.2 Ending a link (D18)

Either side can end it; blocking (D24) also ends it. The trainee is asked what they
want done with coach-origin content; the trainer's side is **not** a choice — D29 fixes
it at aggregates-only. (`trainer_data_choice` was dropped from `trainer_links`
accordingly; only `trainee_data_choice` remains.)

- **Trainee keeps:** everything, always. Their data is theirs. Coach-origin content
  stays unless they ask for it to be removed.
- **Trainer keeps aggregates only (D29)** — period coached, session counts, adherence
  percentages, and the client's display name. **No raw meals, weights, sleep entries or
  chat.** These are computed into a `coaching_history` row at unlink time and are the
  trainer's own business record, not the trainee's health data.
  This resolves what would otherwise be a direct contradiction: §3.4 and §10 mandate
  that an ended link reads **zero rows** with no grace period, so "keep a snapshot"
  could never have meant continued access to live rows. It also keeps §11's
  delete-my-data answer simple — there is no raw copy anywhere to chase down.
- **Trainer may additionally choose "remove the plan I added"** — deletes every mirror
  row where `origin='coach'` and `created_by = trainer`, leaving self-added content
  untouched. This is exactly why `origin` exists in §3.2.

  **`origin` is permanent (D34), and this has a consequence worth being honest about.**
  A trainee who edits a coach-created workout — swaps an exercise, changes the sets —
  does not take ownership of it. The row stays `origin='coach'` and goes with the rest
  when the coach cleans up, taking the trainee's own edits with it. The upside is that
  provenance never lies: an audit trail that says "the coach authored this" stays true
  no matter who touched it afterwards.

  Three things make the consequence survivable, and all three are required:
  - The trainee is **warned with a count before confirming** — "Dana is removing 14
    items, 3 of which you edited" — not told afterwards.
  - Deletion is a **tombstone, not a hard delete** (§2.5), so the rows still exist.
  - Combined with D32's restore-wins rule, **a backup taken before the unlink brings
    them back** as an explicit undelete. This is the recovery path; the unlink screen
    should say so.
- Server access is revoked the instant the link flips to `ended`; the trainer's local
  cache for that trainee is purged on next launch and unreadable regardless, since
  every read re-checks RLS.
- **Phone numbers stop being visible immediately** (D23) and the WhatsApp button
  disappears on both sides.
- The trainee lands back in **self-trainee** mode with a working app — which is what
  makes D10's "leave the plan" a real escape and not a threat.

### 9.3 The WhatsApp handoff (D15, D23)

In-app chat is text only. Photos, form-check video and anything richer move to
WhatsApp, which already solves capture, compression, delivery and storage:

```
┌─ chat with Dana ──────────────┐
│ need to send a form check?    │
│ [ 💬 Continue on WhatsApp ]   │
└───────────────────────────────┘
        ↓ opens wa.me/<their E.164 number>
```

- The button appears only when the other party has saved a number **and** the link is
  active. No number → no button, and the chat is unaffected.
- Numbers are opt-in in profile settings, stored E.164, readable only by active linked
  partners under their own RLS policy (§3.4).
- The app never sends anything to WhatsApp automatically — it opens the conversation
  and the user takes it from there.

**Consequence worth stating plainly:** content moved to WhatsApp is outside this app's
privacy posture, retention rules and audit log. The handoff screen says so once.

---

## 10. Testing

Existing practice holds: fast tests are the default, the simulator is not driven
unless asked, and `pumpAndSettle`-style waits are banned. Additions:

**Sync engine — `WellnessSyncTests`, pure and fast:**
- LWW: newer `updated_at` wins; equal timestamps break ties on `server_seq`
  deterministically; the loser produces a conflict note both sides can read.
- Tombstones: delete on A propagates to B; never resurrects on a later pull.
- Outbox: survives process death; retries with backoff; never duplicates on replay.
- Cursor: a pull interrupted mid-page resumes without gaps or repeats.
- Full round trip: every synced `WellnessModels` type encodes → jsonb → decodes equal.
  Table-driven over all entity types, so a new model field cannot be forgotten.
- **Two-device, one-user** scenarios alongside every trainer/trainee one (§2.2).
- **Catalog carve-out:** starter foods/exercises never enter the outbox; a user-edited
  food (`isStarter == false`) does.

**Local schema (§2.5), all fast, no network:**
- An existing on-device store migrates to the sync schema with zero rows lost, for
  every one of the 14 models.
- Every `delete*` sets `deletedAt` and keeps the row; nothing is hard-deleted.
- Every read path excludes tombstones — one test per store protocol method, because a
  single missed filter resurrects deleted meals.
- `updatedAt` is set on every write, including the 11 models that don't carry it today.
- The purge job drops tombstones past the horizon and nothing else.

**Cursor correctness (§2.6):**
- **Concurrent-writer test**: a slow transaction commits out of sequence order and the
  client still receives its row. This is the test that would catch the sequence-cursor
  data-loss bug; it must exist before T2.

**Local side effects — the §2.3 regressions:**
- Applying a coach change to a `ScheduledEvent` cancels the old local notification and
  schedules the new one.
- Applying a batch reloads widget timelines; a Live Activity for a changed session is
  updated or ended.
- A coach change to nutrition targets writes through to `Preferences`.

**RLS — `SupabaseRLSTests`, against a local `supabase start` in CI. Non-negotiable:**
- A user with no link reads **zero** rows of another user's every table. One test per
  table; this is the test that stops a data breach.
- Viewer cannot write. Coach cannot write nutrition targets. Manager can.
- An `ended` or `blocked` link reads zero rows immediately — no grace period.
- A trainer cannot read a chat thread they are not in, enumerate `profiles`, see
  another trainer's links or invites, or read a phone number without an active link.
- Capability frozen on the link is enforced even after preset definitions change.

**Coach changes:**
- A scheduled change does not touch trainee data before `deliver_at` (the §1 decision).
- Applying is idempotent — a cron re-run does not double-apply.
- Superseding: two changes to one target leave one applied, one `superseded`.
- Mandatory changes expose no undo path at the API level, not merely in the UI.
- Cancelling a pending change leaves no trace in the mirror.
- `deliver_at` composed in the trainee's timezone resolves to the right UTC instant
  across a DST boundary.

**Safety (D24):** blocking ends the link and refuses re-invite; a blocked trainer's
reads return zero; a blocked party cannot read the chat thread; invite rate limits trip
at the documented thresholds; reports write an `audit_log` reference.

**Device wake-up (D36):** a change applied at `deliver_at` results in the trainee's
local reminder being rescheduled — asserted by simulating the silent push through the
sync applier, not by waiting on APNs. A device that misses the silent push entirely
still converges on the next foreground sync.

**Push localization (D37):** every push payload carries `loc-key`/`loc-args` and no
literal body text; every key used exists in `Localizable.xcstrings` in both en and he.
A push string missing from the catalog fails the build, the same way screen strings do.

**Dependency ordering (§2.6):** a batch containing a child before its parent applies
parents first; a batch that fails midway leaves the local store untouched and the
cursor unmoved; a child whose parent is filtered by `visible_from` is dropped, not
orphaned.

**Secrets (§7.1):** a repo scan asserts no `service_role` key or `.p8` file is present
in any client target. This is a cheap test guarding the worst available failure.

**`roster_summary` isolation (D39) — the policy protecting every client list:** a
trainer selecting it reads **only their own rows**, never another trainer's. Also
asserted: it is a **table, not a materialized view** — a schema test, because reverting
that reintroduces three separate defects at once (§8).

**Two-container isolation (D38) — the worst bug this product could have:** after
viewing client A then client B, the viewing store contains **only** B; the trainer's
own store is byte-identical before and after; `hasProfile` and the profile singleton
answer about the right person in every context; and no client row ever appears in the
trainer's own container.

**`audit_log` and `reports` policies:** a trainee reads every audit row where they are
the subject; a trainer reads only their own actions; a non-admin reads no report they
did not file; no client can insert into `audit_log` at all.

**Preset integrity (R21):** every preset granting `read:workouts` also grants
`read:templates` — a table-driven test over all presets, so a new one can't
reintroduce the empty-workouts bug.

**Provenance (D34):** a trainee edit leaves `origin='coach'` unchanged; "remove the
plan I added" tombstones those rows and the unlink screen's warning count matches the
number actually removed; a backup restore brings them back (D32).

**RLS performance (§3.6):** the roster query run as a linked trainer stays within
budget of the same query run as the owner; a policy calling `has_capability` unwrapped
fails the test. Runs in T10's load job.

**Backup restore (D32):** importing a row that has a tombstone clears it and the row
syncs back as an undelete; the import summary counts revived rows separately.

**Erasure (D33):** deleting an account strips the name from every retained
`coaching_history` row while leaving weeks, session counts and adherence intact.

**Accept race (R15):** a pending invite from B accepted while A is still active
returns a typed `already_linked` error, never a raw constraint violation.

**Constraints and visibility floors:**
- **One active trainer (D28):** accepting a second invite while linked fails at the
  database, not merely in the UI.
- **`visible_from` (D16):** a trainee links to A with no floor and to B with a January
  floor; B reads **zero** rows before January while A reads all of them. This is the
  test proving the date is honoured per link rather than per upload.
- **The floor is on `occurred_on`, not `updated_at` (§3.4):** a meal *dated* 2024 but
  *edited* last week stays invisible under a January floor. This one asserts the
  distinction that makes the feature correct rather than approximately correct.
- **Capability list (§3.5):** the Swift enum and the SQL constraint contain exactly the
  same strings; a capability in one and not the other fails the build.
- **Preferences split (D30):** a Manager can write `plan_settings`; no preset can write
  appearance, units or content language, because those never reach the server.
- **Post-unlink aggregates (D29):** `coaching_history` contains counts and percentages
  and **no** raw meals, weights, sleep or chat, asserted field by field.

**Pending overlay (§2.1/R6):** a staged change is visible to the trainer who composed
it and invisible to the trainee until `deliver_at`; cancelling it restores the
trainer's view to the trainee's actual data.

**Backup (§2.4):** importing while linked does not resurrect tombstones; imported rows
flow through the outbox as normal edits.

**Analytics:**
- Fixture cohorts producing each of the four §8 verdicts, asserting the verdict text.
- Day boundaries computed in the trainee's timezone, verified across timezones.
- **Load test: 100 synthetic trainees × 12 months**, asserting the 300 ms budget. CI on
  a schedule, not per commit.

**UI (`WellnessUITests`):** context switching rebinds stores and reloads; leaving a plan
restores a working solo app; the terms screen enumerates the preset's actual
capabilities; the WhatsApp button is absent with no number and after unlink;
`SourceCodeLocalizationTests` covers every new screen; all new strings ship en + he,
including RTL layout for chat.

**Manual, attended (owner: me):** real APNs delivery on device, Sign in with Apple, QR
scanning in poor light, the WhatsApp handoff on a device with and without WhatsApp
installed.

---

## 11. Legal and compliance (D27)

Not a milestone to bolt on at the end — T0 creates the documents, T11 verifies them.

- **Terms of service** covering the trainer/trainee relationship: trainers are
  independent, not employees or agents; the app is a tool, not a party to the coaching.
- **Health and liability disclaimer** shown at onboarding and at link acceptance: not
  medical advice, consult a physician, stop if injured. One person is prescribing
  training loads and calorie targets to another through this app.
- **Privacy policy** naming the data controller, what is stored, where (Supabase
  region), how long, and who can see it.
- **GDPR-style data rights:** export-my-data (the existing `BackupService` export is
  most of this), delete-my-data (§4's account deletion), and a documented breach plan.
- **App Store:** privacy manifest and nutrition labels covering health data, account
  deletion, and a review note explaining the coaching relationship and the D24 safety
  controls.

---

## 12. Milestones

Each ships green with its tests before the next starts. Sizes are relative, not dates.

| # | Milestone | Size | Contents |
|---|---|---|---|
| T0 | Foundations | M | Supabase project, schema v1 incl. `subscriptions` (D21), RLS skeleton, auth (Apple + magic link), profiles, **account deletion**, legal documents drafted, local CI with `supabase start`, delete legacy `android/` (D25) |
| T1a ✅ | **Local schema migration** — DONE | M | **§2.5** — `updatedAt`/`deletedAt`/`serverSeq`/`origin` on all 14 `@Model` classes, every delete becomes a soft delete, every read filters tombstones, purge job. Entirely local, entirely fast-testable, **no Supabase involved. Do this first.** |
| T1b | Sync engine | **L** | `WellnessSync` + `WellnessCloud`, mirror both ways, outbox, **§2.6 commit-visibility cursor**, tombstones, LWW + conflict notes, catalog carve-out, `plan_settings` split, multi-device, **§2.3 local side effects**, §2.4 backup rules. Self-only — no trainers yet |
| T2 | Linking | M | Invites, codes, QR, universal links, terms screen, presets, capability freeze from the §3.5 single source, `visible_from`, one-active-trainer constraint, rate limits, the full RLS suite |
| T3 | Roster + drill-down | M | **Two-container setup (D38)**, `RemoteDataStore`, `ActiveContext`, roster list from the §8 RPC, read-only client screens, container wipe-on-switch |
| T4 | Change composer | **L** | Draft change sets, mandatory flag, scheduled delivery in trainee tz, pg_cron applier, trainee change detail, undo for optional |
| T5 | Notifications | M | APNs Edge Function, **§7.1 secrets handling**, device tokens, five categories, actionable pushes, **silent-push background sync (D36)**, **`loc-key` payloads (D37)** |
| T6 | Chat + sharing | M | Text threads, realtime, unread, "Request a change" deep link, broadcast to all clients, sharing an event/template, **WhatsApp handoff + opt-in phone** |
| T7 | Safety | S | Block, report queue, admin review tooling, abuse rate limits |
| T8 | Analytics | M | Adherence + response views, **`roster_summary` as a trigger-maintained table (D39)**, four verdicts, timezone-correct boundaries, drill-down charts |
| T9 | Link lifecycle | M | Ending a link, trainee data choice (D29 fixes the trainer's side), "remove the plan I added" **with the D34 warning + count**, purge, return to solo |
| T10 | Scale + hardening | M | 100-trainee load test, index tuning, realtime subscription budget, offline/stale states |
| T11 | Ship readiness | M | Privacy manifest + nutrition labels, health disclosures, App Store review notes, en/he for everything incl. RTL chat, security review |

**T1 is the risk, and it is bigger than it looks.** The review found that the local
SwiftData schema cannot support sync at all (§2.5) — that work is now split out as T1a
so it can't hide inside the estimate. A full-mirror bidirectional sync engine with
offline writes is still the hardest thing here, and everything from T3 onward is built
on it. Over-test both halves before T2 starts; a sync bug found at T8 is a rewrite.

### What is built as of 2026-09-04

| | State |
|---|---|
| **T1a** local schema migration | **done** — envelope on 14 models, soft deletes, tombstone filters, purge, two containers |
| `WellnessSync` logic | **done** — LWW + conflict notes, dependency ordering, orphan dropping, commit-visibility cursor, outbox. `SyncTransport` is the unimplemented seam |
| `WellnessTrainer` domain | **done** — capabilities, coach changes + overlay, roster verdicts, client activity, invite codes |
| Trainer/trainee UI | **done against sample data** — start-path chooser, roster, client detail, invite + QR, code entry |
| T0 project setup, T1b transport, T2+ | **blocked** — needs a Supabase project, Apple Sign in key, APNs p8 |

265 fast tests, all green, no simulator and no network in any of them.

### Relationship to Epic O

Epic O (now parked; spec in `docs/archive/ROADMAP_2026-12.md`) ships **first, on its own branch, to `main`**. This branch
then adds D22's step 0 on top of it. Epic O must not be redesigned in anticipation of
this plan — its 13-step flow is exactly what a solo trainee gets, and a coached trainee
simply takes a shorter path through the same step machinery. The `steps: [OnboardingStep]`
array Epic O introduces is what makes that cheap.

---

## 13. Risks and things to watch

- **Full mirror is a large privacy footprint.** Every meal, weight and sleep entry of
  every linked user sits in Postgres. Defensible, but it makes §11 mandatory and means
  encryption at rest, restricted database access, and a breach plan are table stakes.
- **Health data in App Store review.** Coaching plus body data draws scrutiny. Account
  deletion, data-use disclosure, a clear consent moment (§9.1), and the D24 safety
  controls are what get it through. All four are in the plan — keep them there.
- **Editing someone else's body plan is a real-world responsibility.** The audit log,
  the before/after screen, chat recourse, block, and the always-available exit are the
  safeguards. Do not quietly drop one to save a milestone.
- **Trainer authority is deliberately strong** (D6, D8, D9, no quiet hours). That's
  your call and coherent for coaching, but it makes "leave the plan" the only hard
  floor — so it must be prominent, one tap, and genuinely restore a working app.
- **Realtime subscription budget.** A trainer must not subscribe to 100 clients' mirror
  tables. Because `roster_summary` is a real table (D39), they subscribe to **their own
  rows of it** and to their own chat threads — nothing else. Drill-down data loads on
  demand into the viewing container (D38) when a client is opened.
- **The WhatsApp handoff moves content outside your control** — no retention policy, no
  audit log, no deletion on unlink. That's the trade for not storing body photos, and
  it is the right trade, but say it once on screen (§9.3).
- **Scope is now proportionate.** Removing in-app media (D15) deleted an entire
  milestone — Storage, transcoding, resumable upload, signed URLs, expiry jobs and
  image moderation all went with it. If anything else must be cut for a first release,
  it is T7's admin tooling and T8's cohort depth — *not* T6, because text chat is
  load-bearing for D10.
