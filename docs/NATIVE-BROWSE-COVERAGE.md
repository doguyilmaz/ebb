# Native Browse follow-up scope

Recorded 2026-11-14 while auditing native scroll/memory behavior. These remain part of the active native product goal; the scroll patch does not close them.

## Small files must be reachable

A generated folder with 200 tiny files shows 200 files in the native header and “No matching files in this folder” in List. The engine intentionally aggregates files below 1 MB for scan efficiency. The web exposes `/children?small=1`; the native loader requests `/children` without that flag and uses only `items`. This is a presentation/feature gap, not evidence that the scanner lost those files.

Implement a native, bounded way to browse and select small files. Preserve accurate allocated/logical byte meanings: the existing `SmallFile` response carries name, logical size and modification time, but does not contain full allocated-byte item metadata. Do not fill an allocated-size column with logical bytes by assumption. Keep the scan efficient, validate listed paths against the scanned root and preserve execution's fresh identity/guard checks. Exercise empty, tiny-only, mixed, changed, long-name, permission-error and large-directory cases. Do not hide the gap with a renamed empty message alone.

## Navigation and cleanup intent

In the live native table, double-clicking Documents, Scroll QA and Long increases the footer to Review 1, 2 and 3 selected. The current row-selection contract deliberately feeds cleanup selections; removal still requires a separate review and approval. This is not a deletion or authorization bypass. However, ordinary folder navigation accumulating cleanup targets is a poor end-user default.

Separate navigation/highlight from explicit cleanup intent while preserving efficient bulk selection, keyboard access, checkbox state and selections from other folders. Review a concrete interaction model before changing the existing row-selection contract. Verify double-click/Return navigation, explicit checkbox/range selection, context actions, leaving/returning and pre-existing cleanup choices. Do not erase deliberate selections simply because a folder is opened.

## Scaling review

Folder data is bounded to twelve cached snapshots. Scroll positions currently retain every visited context until a root reset. Treat this as a cache-budget review; this audit did not prove a leak from those entries or measure user-visible memory harm. App icon caching also deserves a workload beyond 256 distinct apps before changing eviction policy. Avoid performance claims based only on source shape.

## Review popover transition boundary

Build 0.8.10 /256 passed two individually verified normal Reviews popover open/close pairs. A tightly batched Escape then re-click attempt remained closed, including a subsequent observation; the attempted ten-pair workload was stopped and not counted as passed. Investigate native close-animation/event delivery and store/presenter ownership before calling this a source-attributed bug or claiming it fixed. In particular, inspect will-close/did-close synchronization and ensure an older window's close callback cannot clear a newer window's presentation owner. Use a concrete lifecycle reproduction rather than an arbitrary delay or repeated presentation call.
