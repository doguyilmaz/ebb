# Native task search — 0.8.1 / 245

Date: 2026-11-14. Branch: `feat/native-workspace`. Same checkout; no worktree. Final package: `dist/native-refined/ebb Refined.app`.

## Behavior

Search accepts ordinary task words including **remove app**, **uninstall**, **login items**, **thumbnail**, **permissions** and **restore**. It normalizes case, accents and whitespace, requires every term to match a word prefix, and ranks exact/title matches before broader aliases within each group. Literal paths and dotted file names do not invent task matches. Unsupported DNS, fan-control and speed-boost tasks have no aliases.

Tasks, pages, mounted disks, nonempty cleanup presets and scanned files remain available. File results explicitly come from the last completed scan. Before the first scan, tasks work without issuing a failing file search. Query changes immediately clear old selectable files; request identity and cancellation prevent a slow older response from replacing newer results.

The toolbar and Cmd-K present a native `NSPanel` with `NSSearchField`, a virtual AppKit table, readable custom rows and a small overlay scroller. Selection follows command identity and skips headings. Arrow keys, Return, Escape and ordinary text editing keep their respective behavior. The chosen typed destination is consumed once after the search closes, allowing native sheets and choosers to open from the workspace. Teardown and app shutdown cancel queued actions; unrelated workspace teardown cannot clear the owner's queued action.

## Reproduced defects

- A fresh hosting controller replaced the content bounds with zero. The focused regression failed three checks before the fix: host height `0` instead of `514`, content outside its bounds and an invisible fifth result. Installing the controller now establishes window/view size afterward. Final panel/host: `640 × 514`; list: `640 × 420`.
- A row growing from `28` to `56` points left its cell at `28`, clipping its title. The regression failed size and containment checks before the fix. Cells now resize with rows and invalidate layout when resized.
- Live build 243 still lost intermediate titles after four Down presses. Changing the cell superclass in build 244 did not fix it and was reverted. Build 245 isolates cell foreground content in a layer from custom row-selection drawing. Repeating the sequence retained every visible title and symbol in light/dark appearance. Geometry tests alone did not catch this painting defect.

The original build 239 search was not exposed by available toolbar/shortcut observations. This does not prove that the old UI failed for every user. Early popover probes also had incomplete presentation/accessibility behavior and were replaced during this wave.

## Verification

All **150 release Swift tests pass**, including 20 new catalog/search/native-control/layout checks. They cover matching and nonmatches, retained destinations, stable selection, delayed-response rejection, first-scan behavior, keyboard dispatch, full-location tooltips, ownership teardown, panel placement and row geometry. The full suite retains the earlier maintenance, cleanup, app and duplicate checks.

Final live QA used a separate sandbox app with the existing generated 318-file scan:

- Build 245: toolbar search, Cmd-K, field focus, visible footer and complete titles after selection changes in both appearances.
- **remove app** → Apps, preserving the existing app filter/selection; no removal requested.
- **permissions** → native Help sheet after search dismissal. Done returned to the workspace; no host permission changed.
- **trip** → two scanned files. Down + Return opened the exact `Desktop/old/trip copy.mov` detail, its full location and 4.2 MB size.
- Nonmatching query → empty state. Escape closed a nonempty search; Cmd-K reopened a fresh field.
- Earlier build 242 also checked **thumbnail** → Maintenance; this was not separately repeated on build 245.

QA appearance was restored to Light, QA exited, and the user's Preview remained running. No real scan, GUI cleanup or host maintenance ran. Ownership is unit-tested; two live workspaces were not exercised.

The exact packaged helper passed native integration smoke: authentication, scan, inventories, charts, search/details, reviewed Trash, app-data-only removal/undo and verified duplicate removal/undo fixtures. Candidate and QA bundles passed strict signature verification. Helper SHA-256: `2c4419ef33fe6ef142fb721ef5c305382c03da5e3f2ef8450ca58680980b2ffb`.

## Limits and follow-up

No Go/web source changed; their complete suites were not repeated. Installed service `0.1.6`, user data and comparison packages were preserved. These are focused correctness/UI checks, not an independent security audit, frame-rate measurement or proof of a leak-free lifetime.

At this checkpoint, native state rejected stale responses while backend `App.Search` still collected up to 100,000 matching IDs and sorted those matches. The subsequent [0.8.2 backend work](native-file-search-performance.md) fixes that cutoff, adds cooperative cancellation and records million-entry warm measurements. No backend speed improvement was claimed for build 245 itself. Engine handoff, wider reference capabilities and distribution remain open in [the product coverage ledger](../NATIVE-COVERAGE.md).
