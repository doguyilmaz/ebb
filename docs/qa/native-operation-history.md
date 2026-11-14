# Native cleanup receipts and paged history — 0.8.22 / 268

This pass replaces the Removed files document with a custom AppKit receipt list and a separate native inspector. It keeps every recorded operation type, original and Trash paths, sizes, timestamps, failures and history-receipt warnings. It does not introduce cleanup mutations or import reference-app code/assets.

## Reading and actions

The list leads with the item name and parent location, followed by the human-readable outcome, size, and a two-line local date/time. The selected receipt has a readable heading, its selectable original location, date/size and a short explanation. Exact receipt/review IDs, the recorded Trash path and complete reported errors remain under Receipt details. A long error gets a bounded primary excerpt while its full text remains available in details/help.

Put back stays in the inspector's fixed action area. It is offered only for a completed, unrestored Trash receipt with a recorded Trash URL and identity and without a history-write warning. The engine still validates the real Trash identity and refuses to replace an existing original file. Older receipts retain Show in Trash and Finder guidance. Restored receipts offer Show file. Delete/tool/empty-Trash receipts remain visible without inventing an automatic undo. A completed undo marks its matching original receipt as restored across loaded pages; failed undo events do not do so. Build 267's completed-with-follow-up notice and temporary receipts remain intact.

All receipts, Can put back, Restored and Attention filters operate on the loaded receipts. Search is explicitly named **Search loaded history**; it does not pretend to search unread pages. Load older remains visible when more history is available. Counts distinguish shown and loaded records. A legacy helper keeps its supported `/ops?limit=500` request and discloses the limit when full; newer paging is capability-gated. The installed legacy daemon is not upgraded by this pass.

The native table owns selection, keyboard navigation, virtual cells and scrolling. Appending older pages preserves the selected receipt. A same-source refresh reads until the previously loaded tail so a periodic refresh does not quietly discard the older history the user opened. Prepending new records retains the top visible receipt and its within-row offset. Query/filter/source/connection changes create a different table context. Native menu commands carry a data generation and receipt ID; old commands are retired when rows, context or interactivity change, or the table is dismantled. Menus copy the original location or reveal the appropriate recorded location; Return inspects and does not silently restore.

Loading, refresh, older-page loading, empty/filter results and errors retain the list/inspector geometry. State errors are inline in the fixed footer. A changed cursor asks for refresh and disables another older-page request until that happens. Cancelling/replacing a request cannot publish its old rows/error into a newer request. Stopping the store also cancels a standalone Load older request. Teardown disconnects delegates, data source, target/actions and menu/keyboard/scroll callbacks.

## Paged engine reads

The old `OpLog.List(limit)` decodes the complete JSONL file before trimming. The new read-only **GET /ops/page** capability `operation-pages-v1` reads backwards in 64 KiB blocks with a 1 MiB record bound and a 250-record default (500 maximum). It closes its file before returning and retains no pagination handles. Existing `/ops`, undo success status and restore safety checks stay compatible.

A cursor pins a committed newline boundary at the original log head, a file identity and a small head fingerprint. Later appends therefore do not shift older pages. A typical replacement/truncation or changed head is rejected with **409 / history-changed**. This is append-only-history pagination, not a transactional snapshot of arbitrarily rewritten file contents: it does not hash every older byte to detect all in-place external edits. Partial trailing records wait for their newline. Malformed JSON/blank lines are skipped as in the existing reader; overlarge records fail visibly. Cancellation is checked between block reads/records, not represented as interrupting every possible filesystem stall.

Unsaved restore receipts are merged before their saved append anchors. A session-receipt revision change invalidates a captured cursor, so clients refresh instead of silently omitting a newly completed restore. The cache remains bounded and process-local as documented in build 267. Its rare temporary additions can make a response contain more than the requested count of persisted records; they are not silently truncated out of the history.

## Evidence

[Machine-readable record](native-operation-history.json) holds the final counts, measurements, package hashes and cleanup. The old 500-record client request and card layout were verified in source. These are a missing navigation capability and presentation issue, not a claimed security exploit.

Seven new Go functions cover 1,301 records across pages while new records are appended and timestamps move backwards; large mixed-script records across read blocks; malformed lines and incomplete tails; replacement/truncation/head-change and malformed cursor refusal; empty/cancelled/oversized reads; temporary receipt ordering and revision invalidation; and HTTP traversal beyond 500 records with legacy endpoint/capability compatibility. The endpoint is included in the existing authentication/origin matrix. The full Go suite passes (29 test packages).

The final native release suite passes **213 XCTest + 115 Swift Testing functions**, including fifteen new native functions. They cover accumulation beyond 500, deduplication and escaped opaque cursors, refresh through the previously loaded tail, stale-cursor refusal without losing loaded receipts, legacy fallback/limit disclosure, client-context replacement, cancellation/repeated-cursor refusal and store-stop cancellation. Pure receipt checks cover status filters, legacy Finder actions and failed undo/warning eligibility. Native callbacks cover retired commands, current selection/menu paths and callback teardown.

The 10,001-row fixture creates **6 name cells**. Prepending one record changes scroll y from **5,000 to 5,064**, retaining the same top receipt and within-row offset, and retains selection by receipt ID. Thirty-four nonvisible component renders cover seventeen states in light/dark at 1112×704, including paged, older-loading, changed-page error, refreshing and older-engine states. The native list frame remains **(0, 164, 761, 495)** in every state. Both local date and time fit their fields in these fixtures. Retained examples: [normal](native-operation-history-normal-dark.png), [long name/error](native-operation-history-long-light.png), [restored](native-operation-history-restored-light.png), [unsaved restore receipt](native-operation-history-receipt-dark.png), [older pages](native-operation-history-paged-light.png), [page error](native-operation-history-page-error-light.png), [reading older](native-operation-history-older-loading-dark.png) and [older engine](native-operation-history-older-engine-dark.png). The [first date render](native-operation-history-before-date-dark.png) records the truncation corrected during visual review. All 78 web tests, 241 expectations, type checking and the production build pass; web presentation is unchanged.

The final public footer says **Latest 500 available**, with the service requirement in help instead of an engine label. Component renders were repeated after this wording refinement.

The first native compile reached a MainActor formatter from a value model; item naming now uses Foundation value formatting. The first render also exposed date/time truncation and a long restored-event sublabel; final views use separate date/time lines and a shorter secondary label. Those implementation corrections are separate from a claimed product vulnerability.

A single warm synthetic benchmark on Apple M2 Pro, 100,000 receipts and 250 returned entries, measured the existing reader at **202.95 ms / 154,127,374 allocated bytes per call**, the first new page at **0.521 ms / 240,747 bytes**, and an older page at **0.509 ms / 241,232 bytes**. Allocation totals are not peak RSS or a leak measurement; this fixture is not a cold real-disk or whole-app responsiveness benchmark.

| Before | After | Why |
| --- | --- | --- |
| Only the latest 500 receipts are reachable in the native UI | Capability-gated older pages with a captured append head | Keep earlier cleanups accessible without page shifts |
| Every limited read decodes the entire log | Backwards block reads with bounded retained page data | Avoid large repeated allocation for a small visible page |
| Full paths, badges and controls repeat in tall document rows | Virtual native name/location and outcome/value columns, separate inspector | Make history scannable while keeping full details available |
| Date/time truncates in the first table render | Separate local date and time lines | Read both values at the declared minimum size |
| New records shift the row being read | Receipt-ID reading anchor and retained within-row offset | Keep metadata refresh from moving the reader's place |
| A newly failed receipt write can disappear between page requests | Session revision invalidates the old cursor | Refresh against the actual completed restore history |
| A refresh can replace an already expanded older history with one page | Refresh continues through the prior loaded tail | Preserve the user's browsing depth |
| An obsolete menu or pending older read can outlive its page context | Generation checks, request cancellation and teardown | Keep native commands/results tied to their current receipts |

## Boundaries

Computer use again returned **“Sky Computer Use native pipe startup failed”** and **“The browser access host is unavailable”**. No external UI was driven using shell events or AppleScript. AppKit/SwiftUI component images and direct native callback checks do not prove live pointer selection, real focus/menu traversal, screen-reader behavior, trackpad inertia, perceived motion/FPS or whole-app zero leaks. Those remain open in the continuing audit.

Global search across unread receipt pages is not included; the scope of loaded-history search is visible. The web UI retains its existing receipt endpoint/presentation. The real installed-service upgrade/rollback flow, remaining reference capabilities and App Store distribution also remain work. No user cleanup is used for design QA.

The exact final 0.8.22 / 268 helper passes native integration and separate engine handoff checks. The paging smoke seeds 1,055 synthetic receipts in its disposable Demo home, compares the entire paged order (including temporary restore receipts) with the existing complete response while a later record is appended, then refreshes to observe that later record. Seeded command receipts are data only; no seeded command is executed. Existing exact-byte restore, app-data-only removal and verified-duplicate controls also pass. Candidate and closed private QA copy pass strict signatures, and the preserved installer hash is unchanged. The QA app was not launched.

After all owned jobs and native executables were terminal, `macos/.build` and all completed owned render directories were removed (**527.9 MiB of allocated tree data**). Nine small review images and text logs remain. Comparison apps, the installed daemon and preserved private QA fixture were kept.
