# Native app-list work and cancellation — 0.8.33 /279

This wave starts at `9bd5180` on `feat/native-workspace`, in the same checkout. **294 XCTest +211 Swift Testing =505 functions passed** in release mode with one build job. Eight functions were added: six listing/order/lifetime/measurement checks and two icon-service cancellation checks. The native product goal remains open.

## Verified work

The Apps Library previously filtered/sorted its complete inventory from a SwiftUI computed property. Unrelated body evaluations could repeat that work. The native coordinator also compared complete app values, including related-file metadata, and linearly searched for the selected path on each update. This is demonstrable repeated work; these measurements do not establish it as the main cause of reported visible stutters.

`InstalledAppsState` now owns one immutable listing for its current inventory, query and sort. Selections, Library/Updates switches, running-status changes and removal choices reuse that result. The listing has a path-to-row index, including first-row behavior for duplicate paths. Metadata/search/sort changes produce a new result; an unchanged inventory or repeated identical filter/sort assignment preserves it. The coordinator uses listing identity to detect content changes, compares order only for a new listing, and looks up selection by path. The expensive input transforms remain synchronous on MainActor when their actual inputs change; this is not an off-thread search implementation.

The icon actor previously invoked its reader even when the calling request was already cancelled. It now checks cancellation before cache/read work and again before storing a completed read. Controlled temporary-file reader fixtures verify no read for a cancelled new request, no cached return for a cancelled request, and no cache insertion when cancellation occurs during a synchronous read. A subsequent active request reads normally. An already-started synchronous NSWorkspace/image conversion cannot be interrupted by this change. Icon caching is still bounded and keyed by path; detecting same-path icon replacement remains open.

## UI review

| Before | After | Why |
| --- | --- | --- |
| Every Library body evaluation performed filtering and sorting | One listing result retained until inventory/search/sort changes | Keep selection and ordinary view updates away from repeated ordering work |
| Every table update compared complete values and searched for the selected path | Listing identity and a path-to-row index | Cheap warm updates without a recursive metadata comparison |
| A view observed newly mapped inventory paths during body evaluation | The state reconciles real inventory changes and chooses an initial visible row | Remove another full-array mapping from ordinary view updates |
| Cancelled icon requests could still invoke the synchronous reader | Cancellation checks before read/cache work and before cache insertion | Skip obsolete queued work without inventing a hard interruption guarantee |
| A performance change could accidentally alter app order or retained choices | Existing natural-name/size/Library ordering, search intent, app choices, scroll and table lifetime checks pass | Preserve all existing functions and native navigation behavior |

The 18 Library component states cover normal, search, no-match, long multilingual name, duplicate app copies, running, kept choices, loading and empty in both appearances. Every populated Library list remains 330×485 points. The existing Apps Updates state checks retain `(0,238,345,411)` at 900×704 and 1112×704. Four representative Library images are retained here. Ten matched Update/Library/review PNGs are **byte-identical** to retained build278 renders. These are nonvisible component hosts, not live window interaction or proof of perceived smoothness.

## Measurements and lifetime

The original per-evaluation ordering algorithm was extracted without changing its filter/comparator semantics. A 2,000-app warm model fixture runs seven batches of 20 selection updates. Each baseline iteration recomputes ordering and finds the path; the new iteration sets selection and reads the retained listing index. It checks an accumulated result so outputs are consumed. The final release run reports:

| Model work, per batch of 20 | Median milliseconds |
| --- | ---: |
| Repeated original ordering + linear path lookup | 14.4758 |
| Retained listing + indexed selection updates | 0.0288 |

Initial inventory reconciliation and listing construction took 1.2543 ms in this fixture. This comparison excludes native drawing, actual SwiftUI body scheduling, disk/engine I/O, cold startup and FPS. It is a narrow cost reduction, not an end-to-end speedup claim. A separate native table fixture exposes seven reusable cells for 10,000 rows and performs 200 running-status updates with **zero full reloads** and unchanged reading position; its complete initial load plus updates took 3.54 ms on this run, not a frame-rate measurement.

Search-by-name/bundle ID, natural numeric name order, total/Library sizes, restored search intent, metadata refresh at the same path, retained explicit keep choices, removed-app pruning and duplicate paths are checked. A superseded listing deallocates, and a snapshot retained by a native table deallocates after detach. Existing icon-view weak ownership and late-read guards still pass. These focused lifetime assertions do not prove zero leaks over the whole application lifetime.

## Packaging and boundaries

The 0.8.33 /279 prepare-only package passed strict deep signature verification and all three exact-helper native integration, handoff and Demo service-review probes. Exact binary hashes are recorded in the accompanying JSON. The ordinary 0.8.31 /277 target retained its captured directory identity and five file hashes, with PID 94172 still running; its in-memory build is not verified and it was not restarted. Comparison Preview and the installed service are preserved. The isolated QA copy is updated only while closed and is not launched. No host Homebrew commands, real cleanup, app quit, App Store operation or service change was requested by this wave.

Live CUA still returns `Sky Computer Use native pipe startup failed` and `The browser access host is unavailable`. No external-UI fallback was used. Remaining work includes live pointer/keyboard/trackpad and perceived motion, cold startup and real-data profiling, complete lifecycle/security review, same-path icon invalidation, updater-source coverage and the wider capability gaps in [native coverage](../NATIVE-COVERAGE.md).

Go/API and TypeScript/schema sources did not change. Prior full 29 Go packages and web 78 tests/241 expectations/typecheck remain earlier evidence; the web production bundle was rebuilt with 0.8.33. Publisher code did not change; the thirteen publisher/script fixtures passed in 278. This wave uses its real staging/publication path again and separately checks the actual package.

[Exact metrics, checks, hashes and cleanup](native-app-list-work.json).

## Completed-artifact cleanup

After all owned jobs ended, **600.98 MiB allocated** of SwiftPM and temporary renders were removed. Four selected new Library images, the ten matched prior renders, current/recent prepared candidates and small logs remain. The normal running app, comparison app, installed service, private QA and installer fixture were preserved. No worktree was created; disk-wide free-space change is not wholly attributed to this cleanup.
