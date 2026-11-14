# Native Browse follow-up scope

Recorded 2026-11-14 while auditing native scroll/memory behavior. These remain part of the active native product goal; the scroll patch does not close them.

The first two gaps below are addressed in **0.8.11 /257**. [Implementation, native QA and limits](qa/native-browse-small-files.md) record the concrete behavior. The scaling, transition and incremental-scan follow-ups remain open.

## Small files must be reachable

A generated folder with 200 tiny files shows 200 files in the native header and “No matching files in this folder” in List. The engine intentionally aggregates files below 1 MB for scan efficiency. The web exposes `/children?small=1`; the native loader requests `/children` without that flag and uses only `items`. This is a presentation/feature gap, not evidence that the scanner lost those files.

Implemented: an additive capability-gated directory endpoint streams native small-file metadata through root-confined descriptors, bounds retained results and searches the full folder before limiting. Allocated and reclaimable meanings stay separate. Small files support details, review, Trash and Undo; totals refresh after cleanup. The compact scan tree still aggregates small files.

## Navigation and cleanup intent

In the live native table, double-clicking Documents, Scroll QA and Long increases the footer to Review 1, 2 and 3 selected. The current row-selection contract deliberately feeds cleanup selections; removal still requires a separate review and approval. This is not a deletion or authorization bypass. However, ordinary folder navigation accumulating cleanup targets is a poor end-user default.

Implemented: row highlight supports navigation, Shift/Cmd ranges and keyboard focus independently of cleanup. Checkboxes, Space and the multi-item context action express cleanup intent. Native QA verified navigation without new cleanup selections and retained deliberate choices across folders. The shared table has explicit teardown and disables native actions while data is stale.

## Scaling review

Folder data is bounded to twelve cached snapshots. Scroll positions currently retain every visited context until a root reset. Treat this as a cache-budget review; this audit did not prove a leak from those entries or measure user-visible memory harm. App icon caching also deserves a workload beyond 256 distinct apps before changing eviction policy. Avoid performance claims based only on source shape.

## Review popover transition boundary

Build 0.8.10 /256 passed two individually verified normal Reviews popover open/close pairs. A tightly batched Escape then re-click attempt remained closed, including a subsequent observation; the attempted ten-pair workload was stopped and not counted as passed. Investigate native close-animation/event delivery and store/presenter ownership before calling this a source-attributed bug or claiming it fixed. In particular, inspect will-close/did-close synchronization and ensure an older window's close callback cannot clear a newer window's presentation owner. Use a concrete lifecycle reproduction rather than an arbitrary delay or repeated presentation call.

## Immediate incremental scans can miss a new folder

The 0.8.11 final race run exposed a real intermittent freshness observation: the existing partial-result test creates a new Downloads folder immediately after its baseline, then performs a default incremental scan. Planning sometimes reports its small files as outside the last scan because their parent is missing. The dedicated race repetition failed 2 of 15 runs before isolating the fixture. This is not labelled a receipt failure or a newly proven security defect. FSEvents flush/replay completion, journal availability and watcher ownership need a focused regression and fix; the precise cause is not established by this observation.

The receipt test now requests an explicit full scan, so it independently verifies a completed Trash receipt when history saving fails. Native toolbar full scans, native Trash/Undo and both packaged smoke flows passed. **The incremental freshness issue remains open**, with its original failure evidence retained in the local QA log; changing the receipt fixture does not count as fixing it.

0.8.12 /258 adds a positive private-marker acknowledgement, context-bound failure/cancellation, per-file notifications normalized to folders and watched-root replacement detection. The independent reproduction first failed 6/30 times; 30 cold and 30 live cases then passed while remaining incremental, and content-only/burst changes matched full enumeration. The native copy no longer promises that an unchanged journal result proves the previous scan current. [Exact tests, comparisons and native renders](qa/native-scan-freshness.md) record the scope. FSEvents has no universal ordering guarantee, so stronger synchronization remains open. Live toolbar/popover QA of this candidate is also pending because the native computer-use host failed to start; component renders do not substitute for that interaction check.

## Small-file detail layout

The new small-file detail flow works, but its fixed 720×650 sheet leaves substantial blank space for a file with no findings. Review a bounded, stable detail layout with useful metadata and appropriate sizing. Avoid a loading-to-result resize or removing notes/actions just to shorten the sheet.
