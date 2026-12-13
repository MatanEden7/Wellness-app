# iCloud sync — how to switch it on


> **Check first (2026-12-12):** App Review Guideline 5.1.3(ii) is quoted as "may not
> store personal health information in iCloud". Whether a private CloudKit database
> counts is unclear — ask App Review before switching sync on. See
> `docs/APP_STORE_GUIDE.md`.

Status: **groundwork done, switched off.** Everything in the code is ready; what is left
needs the paid Apple Developer account. ROADMAP Epic P1.

## What it gives

Every change saves to the user's own private iCloud right away. A new or replacement
phone, an iPad, or a future Watch app gets the same data after signing in to iCloud. No
server and no login, and only the user can see the data (Apple's private CloudKit
database, not readable by the developer).

## Already done (in code)

| Piece | Where |
|---|---|
| Schema 2.0.0, CloudKit-shaped: no `.unique`, a default on every attribute, no relationships | `WellnessPersistence/SwiftDataModels.swift` |
| 1.0.0 frozen, lightweight migration 1 → 2 (existing phones upgrade in place, no data rewritten) | `SchemaV1Models.swift`, `WellnessContainer.swift` |
| Test: a 1.0.0 store on disk opens as 2.0.0 with its rows | `SwiftDataStoreTests.v1StoreMigratesToV2` |
| Test: the schema stays CloudKit-legal | `CloudKitSchemaTests` |
| Merge copies of one id (newest write wins) | `SwiftDataStore.deduplicate()` + `DeduplicateTests` |
| Upsert by id, soft deletes (tombstones), a sync clock on every row | `SwiftDataStore`, `SyncMetadata.swift` |
| The switch | `ReleaseScope.syncsToICloud` (false), `ReleaseScope.iCloudContainer` |
| Container option | `WellnessContainer.create(iCloudContainer:)` |

## Switching on (≈ half a day)

1. **Paid Apple Developer account** (**me**), and the app's team set to it in Xcode.
2. Xcode → target **WellnessApp** → Signing & Capabilities:
   - **+ iCloud** → tick **CloudKit** → add container `iCloud.com.matan.wellnessx123`.
   - **+ Background Modes** → tick **Remote notifications** (lets iCloud push changes).
3. `ReleaseScope.syncsToICloud = true`.
4. Run `deduplicate()` after remote changes arrive: observe
   `NSPersistentStoreRemoteChange` in the app and call it (then reload the stores).
5. Seeded starter content: each device seeds its own starter foods / exercises with the
   same ids, so the first sync makes copies — `deduplicate()` folds them. Check once on two
   devices.
6. CloudKit Dashboard → deploy the schema to **Production** before an App Store build
   (development schema is created automatically by the first debug run).
7. Settings: add an "iCloud sync" row showing on / account missing (`CKContainer.accountStatus`).
8. Test on two devices signed into the same iCloud: add, edit and delete a meal on one,
   see it on the other; airplane mode on one, edit both, reconnect.

## Rules from now on

- Never add `@Attribute(.unique)`; give every new attribute a default or make it optional.
- Keep references by id (no `@Relationship`); if one is ever needed it must be optional
  with an inverse.
- Every model change needs a new schema version (current: 5.0.0): freeze the previous
  one the way `SchemaV4Models.swift` froze 4.0.0, and add a stage. Progress photos (Pro
  F5) are files outside the store: only their ids sync, the images never do. Day-keyed tables
  (`SDWaterDay`) use a fixed id per day so two devices update one row; `deduplicate()`
  merges the copies sync brings in.
- `CloudKitSchemaTests` fails on any of the above.

## Not covered by iCloud

Settings in `UserDefaults` (they stay per device; can move to `NSUbiquitousKeyValueStore`
later), the Health connection (a device permission by design), and Android.
