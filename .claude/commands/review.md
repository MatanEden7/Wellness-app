Report-only review of the current diff (uncommitted changes, or a range if given as an
argument). Do not fix anything — this command is for surfacing findings, not applying
them.

Check for:
- correctness bugs
- architecture issues (wrong layer — UI → Stores → Services/Persistence → Domain →
  Models; duplicated state; a second source of truth; stringly-typed values where an
  enum exists)
- duplicated logic that should reuse an existing view/store/service
- data integrity (updates that overwrite fields they don't own, missing tombstone
  filters, day logic on raw `Date` instead of `LocalDate`, `Date()` instead of an
  injected `now`)
- missing localization (hardcoded user-facing strings — must be
  `Text("key", bundle: .module)` / `String(localized:bundle:)` with en + he in the
  String Catalog; units and plurals included)
- accessibility gaps (icon-only buttons without `accessibilityLabel`, charts without
  labels/values)
- concurrency (main-actor state touched from `Sendable` closures, work on the main
  actor that belongs in `SwiftDataStore`)
- performance (heavy computed properties re-run per render, full-table fetches,
  N+1 queries)
- swallowed errors (`try?` / `catch {}` without logging or a user-visible state)

Rank findings by severity. Cite `file:line`. If nothing's wrong, say so — don't invent
findings to fill space.

For a deeper, multi-agent pass use the `/code-review` or `security-review` skills
instead — this command is the quick pass for what's in flight right now.
