Draft a short implementation plan for the task described as this command's argument
(or the most recent request in conversation, if none given).

Only worth a plan when the task involves one of: multiple files across different
layers (screen + store + persistence, not just "two views"), an architecture change,
a store/state change, a SwiftData model change (needs a lightweight-migratable
attribute or a `SchemaMigrationPlan` stage), or a routing change.
Otherwise skip this and just implement.

Output at most 6 bullets: what changes, in which files, in what order, and the one or
two decisions that could go either way (flag those explicitly rather than picking
silently).

Don't start implementing until the plan is confirmed.
