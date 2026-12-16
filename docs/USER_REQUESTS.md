# User requests log (business chat)

Every instruction the user gives in the business/coordinator chat, written down at once so nothing is forgotten.
Newest first. Status: OPEN / IN PROGRESS / DONE.

## Standing rules
- Deploy every phone/simulator install and ipa with **all features on** (all `pro…`/`shows…` flags true except `proSubscription`), unless told otherwise. Flags are reverted after the build and never committed on.
- Log every user instruction here right away.
- Check the sub-agents every 10 minutes: their progress, and whether they need help.
- When the credits run out, continue automatically after they refresh, for me and for all the agents. Never stop.
- Before assigning work to a sub-agent, make sure no other agent is working on the same area or files. Give it to the agent that owns the area, or wait until that agent is free.
- Big features (Custom Home F6) go on a separate review branch (`custom-home-review`). The user checks it before it is merged into the working branch.
- Agents work in finish credits mode and validate their own work. The coordinator reviews and merges.
- "Remove" means park the feature behind a ReleaseScope flag; never delete code.
- Never push without asking.
- Never commit or merge into `main`: the user merges to main personally. Commits on the finish-credits/review branches are fine. Review branch → working branch only with the user's OK.
- Finish credits mode = never stop, and keep the sub-agents running (resume them after usage limits).

## For you
- Proofread the widget texts: `docs/WIDGET_COPY_PROOFREAD.md` on the `custom-home-review` branch, one checkbox per row.
- Proofread the Home card titles: "מעקב מים", "צום לסירוגין", "התובנות שלכם", plus "כבר בבית", "הוספה לבית", "חיפוש ווידג׳טים", "למחוק את העמוד?", "עמודי בית נוספים", "עמודים נוספים והגדרות ווידג׳טים", "חזרה לברירת המחדל", and the explanation lines in the widget settings sheet.

- Review checklists for F6 on the phone: `docs/FEATURE_BRIEFS.md` §25 on `custom-home-review` ("How to review F6" + "How to review the widgets").

- Decide the Services coverage floor (95; it measures 90.8%, or 95.3% if the live HealthKit/StoreKit code that only runs on a device is left out of the count). Options: leave that code out of the count / lower the floor to 90 / leave the check failing. Persistence and Stores now pass. See `docs/TESTING.md`, "Floors waiting on a decision" (custom-home-review). The gate was broken before and measured nothing; it measures now.

## Log

### 2026-12-14
| # | Request | Status |
|---|---|---|
| 48 | Send a one-line update per finished feature/fix to session_01FzzVBURUiv7Wa5VtsVv9jJ ("Wellness app status", Claude Duet): "ID Short name: tests passed/failed/not run, deployed yes/no" | ACTIVE (standing rule) |
| 47 | "write the status again" — accessibility/legal status rewritten in Hebrew | DONE |
| 46 | "write in hebrew from now on on this chast" — replies in this chat in Hebrew from now on | DONE |
| 45 | "please give me the status about the accessaility and laws and all in israel" — status report | DONE |
| 44 | "please upstream all the content i want to acess from github" — pushed finish-credits-20261211-1641 + custom-home-review to origin (not main). Repo is PUBLIC | DONE |
| 43 | "fix this when fixed and tested deploy like always — ISSUE WHEN ADDING WIGHT THE NUMBERS NOT ADDING THERE JUST AFTER DELETEION IT START WORKING" — fixed (BR-5, 3e44f4e on custom-home-review): Home refreshes before the Apple Health write; fast passed; installed all-features on iPhone + simulator | DONE |
| 42 | "run it on my ip[hone and simulator with all my premium features and all" — latest review build with all pro/shows flags on (proSubscription off) launched on iPhone + simulator | DONE |
| 41 | "please stop when you fiinish your current going tasks" — all three agents finished and stopped; final merge into custom-home-review (dd74bed event sheet, 036d5df+dd6a53a label scan, d26330a data freshness), fast passed, installed all-features build on iPhone + simulator; cron stopped | DONE |
| 40 | (auto) Agents paused on 5-hour limit (reset 11:00) and a network drop; all resumed. Merged earlier: custom-home d59c514 (calendar day view), food-search 6f4ffb3 (one tap less per logging path, docs/LOGGING_SPEED.md), widgets 2db7073 (Watch pixel audit). Fast passed. Installed on simulator; iPhone unavailable (not connected) — install pending | DONE |
| 39 | (auto) Merged custom-home 837b5e8 + b508895 (29/37 widget "…" fixed; fasting flake was a live timer, now frozen in tests) + widgets bb20ce2 + 206572c (extension views pixel-tested; Live Activity/Dynamic Island/favourites fixes). Fast passed. Installed all-features build on iPhone + simulator | DONE |
| 38 | (auto) Merged food-search ebd7e43 (custom foods: safe edit/delete, duplicate warning, kcal check). Strings conflict merged. Fast passed (fasting "…" check passed this run, likely clock-dependent, custom-home checking). Installed all-features build on iPhone + simulator | DONE |
| 37 | (auto) Merged food-search b350361 (repeat a past meal) + custom-home a46649f (calendar month marks, legend, VoiceOver per day). Localizable.xcstrings + CHANGELOG conflicts resolved (JSON 3-way merge, nothing lost). Fast: 1 new widget "…" (fasting large xxxLarge) sent to custom-home. Installed all-features build on iPhone + simulator | DONE |
| 36 | (auto) Merged food-search df55b5f + 28c17ea (pick several foods, add to a meal in one step, one undo) + widgets a61220e (truncation audit; extension text shrinks before "…"). Fast passed. Installed all-features build on iPhone + simulator. Custom-home: fixing 37 "…" cases in shared widget views | DONE |
| 35 | (auto) After usage reset: merged custom-home e70b3cc (BR-4 calendar loads a window, pages older months) + widgets cb0dbbc (empty widgets open their next action). CHANGELOG conflicts resolved. Fast passed. Installed all-features build (incl. previous pending batch) on iPhone + simulator. Food-search multi-add (df55b5f) held back until tested | DONE |
| 34 | (auto) Merged custom-home 89f6de9 (cold start flat with history, first-day prompts instead of zeros) + food-search d686678 (search screen UX). CHANGELOG conflict resolved keeping both. Fast passed. Usage limit reached right after; install of this batch pending | DONE |
| 33 | (auto) Merged widgets 303109e (Live Activity lifecycle, stale/end states, restart after system cap) + food-search 610ba00 (online search: rate limit, no-answer state, dedupe). Fast passed. Installed all-features build on iPhone + simulator. Next for food-search: search screen UX | DONE |
| 32 | (auto) Merged widgets 225f938 (reload only changed widget kinds, clock-driven refresh) + food-search 3f06260 (personal ranking from logging habits). Fast passed. Installed all-features build on iPhone + simulator. Next: Live Activities RTL polish, online OFF search robustness | DONE |
| 31 | (auto) Merged custom-home 1b8f0b8 + 2070561 (VoiceOver actions, Reduce Motion everywhere, real large-text probe: no clipping) + food-search 453babf (spacing/hyphen/typo-tolerant search). Fast passed. Installed all-features build on iPhone + simulator. Next: Home cold start + first-day, personal search ranking, widget reload budget | DONE |
| 30 | (auto) Merged food-search 875bdbb (search 13× faster per keystroke, same results) + widgets a44efc5 (widget text capped at xxxLarge, RTL overflow audit). Fast passed. Installed all-features build on iPhone + simulator. Next: Hebrew-tolerant search, widget reload budget, Home accessibility | DONE |
| 29 | (auto) Merged custom-home 90f51c4 (timing tests load-proof, coverage gate survives a failing test) + 1c89053 (gallery search tests). Fast passed. Installed all-features build on iPhone + simulator. Food-search agent resumed: index ~4× slower than a plain scan, fixing | DONE |
| 28 | (auto) Merged widgets cb1d0d3 (ProSubscription 100%, HealthKit mapping extracted; Services 91.5% / 96.0% without device-only) + 3c0e627 (Watch Smart Stack relevance, hidden) into review. Fast passed. No visible change, no install | DONE |
| 27 | (auto) Both agents paused 2026-12-14 → 2026-12-16 01:00 on the weekly usage limit; resumed on their pending tasks (custom-home: timing-test fix; widgets: ProSubscription coverage) | IN PROGRESS |
| 26 | (auto) Merged into review: widget snapshot writer 94%, Stores 90.9%, Watch hardening. Fast: 1 failure, the known food-search 60 ms timing test (113 ms at load average 36 from parallel builds). Custom-home is fixing it now | DONE |
| 25 | (auto) Merged into review: Persistence 99.6%, Stores 91.7% (both above their floors); Services needs your decision. Custom-home now fixing the timing-test flake under coverage | DONE |
| 24 | (auto) Merged into review: coverage gate fixed (it measured nothing before), Persistence coverage 54→97%, Watch glance + actions (hidden). Agents raising Stores/Services coverage | DONE |
| 23 | (auto) Merged into review: widgets ship-readiness (old data no longer blanks widgets, exact widget list with flags off, review checklists in FEATURE_BRIEFS §25). Widgets agent next: the Watch app screen and actions (hidden) | DONE |
| 22 | (auto) Merged into review: StandBy widgets, "היום במבט אחד", controls build setting, theme-surface contrast, widget settings sheet, cleanup. Coverage gate found broken on both branches; custom-home is fixing it | DONE |
| 21 | (auto) Resumed after a ~5h pause. Merged into review: VoiceOver phrases, 4.5:1 contrast, large-text-safe edit mode, favourite-meals widget + control. Installing with all features + Control Center controls on. Both agents given next cycles | DONE (installed on both) |
| 20 | (auto) Merged into review: DST-safe widget days, 6-hour stale-data hint, widget copy proofread list | DONE |
| 19 | (auto) Merged into review: flags-off parity and backup tests, Watch ship-readiness, VoiceOver phrases, stray cache files removed. Installed on the iPhone and simulator, all features on | DONE |
| 18 | (auto) Merged into review: Home self-review fixes (scroll perf, layout reset bug), gallery search and badges, page delete, Watch complications (not shipped). Installed on the iPhone and simulator, all features on | DONE |
| 17 | (auto) Merged into review: fasting Live Activity (Lock Screen + Dynamic Island), corner buttons on small widgets; fast tests pass. Install waits for custom-home's current cycle | DONE |
| 16 | (auto) Merged widgets into review: Control Center controls, Smart Stack, "Calories & macros" Home Screen widget; fast tests pass. Widgets agent next: fasting Live Activity, rest timer, Watch widgets | DONE |
| 15 | (auto) Installed on the iPhone and simulator, all features on: nutrition card back, gallery has the old cards. Sim found the water card button overlapping its value; sent to custom-home | DONE |
| 14 | Bring back the whole original Home (pre-widgets) as the default, with its design kept. Keep all the new widgets as options; the user chooses | DONE: merged into review, installed on the iPhone and simulator. A Home you already edited stays as is; "איפוס" in edit mode returns to the original |
| 13 | Keep going; when the credits run out, continue after they refresh | ONGOING (the 10-min cron resumes me and the agents after a reset) |
| 12 | Check the agents every 10 min for progress and to see if they need help | ONGOING (10-min cron, session-only) |
| 11 | (auto) Merged widgets cycle into review (live fast timer, widget settings, Lock Screen views, safe taps); fast tests pass. Next install waits for the nutrition card (#10) | DONE |
| 10 | DONE — Bring the old combined nutrition view back (calories + macro bars) as the default, and keep it as a gallery option next to the single widgets. Keep the regular bars option. Assign it only when no other agent is working on that area | IN PROGRESS (custom-home agent, owner of the area) |
| 9 | (auto) 80df461 installed on the iPhone and simulator, all features on: Apple widgets now use the in-app look (19 widgets) | DONE |
| 8 | (auto) 94c4963 installed on the iPhone and simulator, all features on: new rows + single widgets + Apple widgets. Sim check found 3 layout issues, sent to custom-home | DONE |
| 7 | Keep everything running and never stop; don't merge to main; commits on finish-credits are OK; keep the sub-agents working | ONGOING (standing rule) |
| 6 | "install and build now" | DONE (iPhone + simulator, review branch, all features) |
| 5 | Status report + reinstall on phone and simulator with all features | DONE |
| 4 | Write every request into an md right away | DONE (this file) |
| 3 | Custom Home rework (details below) | IN PROGRESS (agents custom-home + custom-widgets) |
| 2 | Ask questions before designing. Answer: rows are custom | DONE |
| 1 | Always deploy all features unless told otherwise | DONE (standing rule) |

**Custom Home rework (request 3)**
- Pick any single widget; no more bundles of several metrics.
- Rows fit themselves:
  - 1 widget fills the row.
  - 2 widgets get half each.
  - Dragging a third in shrinks all three to thirds.
  - Removing one makes the rest grow to fill the row.
- A "big" option, like an iOS Large widget.
- Every widget designed cleanly, showing its results properly.
- Clean edit mode.
- Every widget also available as an Apple Home Screen widget (plus the Lock Screen).

### 2026-12-13
| # | Request | Status |
|---|---|---|
| 3 | Custom Home on a separate review branch; validate the agents; finish credits mode | DONE: `custom-home-review` |
| 2 | Plan Custom Home (pages + widgets) business-wise and start agents | DONE: FEATURE_BRIEFS §25, F6 |
| 1 | Install on the iPhone with Pro and all features | DONE |

### Earlier
| Request | Status |
|---|---|
| App crashing: fresh app with only Health data, no crash | DONE (BR-3 fixed, reinstalled fresh) |
| wellnessX.ipa in Downloads and iCloud Downloads | DONE (free signing expires 2026-12-18) |
| Keep all agents working in finish credits mode | ONGOING |
