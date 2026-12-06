# Native small-file Browse — 0.8.11 /257

Date: 2026-11-14. Same `feat/native-workspace` checkout; no worktrees. Candidate `dist/native-refined/ebb Refined.app`, build 257. Installed legacy and Preview packages/services were preserved. The QA copy used only the private sandbox home.

## Behavior and design review

| Before | After | Purpose |
| --- | --- | --- |
| A tiny-only folder reports files in its header but an empty native List | List requests allocated small-file metadata as well as stored scan children | Reach the files represented by the aggregate |
| Double-clicking folders also increases cleanup selection | Native highlight and cleanup checkboxes have separate owners | Exploring does not imply removal intent |
| A row action and a cleanup action share selection state | Return opens; Space, checkbox and bulk context actions include items | Keep native keyboard/range efficiency with explicit intent |
| An async folder change can briefly reload no rows | Keep the previous native document until fresh data is ready; disable its actions | Avoid clamping saved scroll positions or acting on stale data |
| Only the first limited set can be filtered locally | Search runs across the full folder before retaining the largest matches | Find a specific small file beyond the initial 2,000 results |
| Compacted small-file cleanup cannot remove a stored node | Re-list each affected containing directory on a working tree copy | Update count, allocated totals and charts after Trash and Undo |

The status and keyboard hint occupy a fixed 34-point footer with 13-point text. Loading, result-limit notices and read errors reuse that space. It does not introduce a popup, large progress surface or layout animation. Existing graphs and Large files remain available. The only deliberate delay is a cancellable 150 ms search debounce to coalesce typing; navigation is immediate.

## Native metadata and safety boundaries

`directory-list-v1` gates the additive API. Older engines retain their stored-child fallback with an explicit small-file limitation. The older web `/children` response is unchanged. No WebView or file-content reader was introduced.

The macOS visitor uses the existing `getattrlistbulk` C implementation with fixed scratch buffers and root-relative `os.Root` descriptors. It rejects a replaced symlink root and descendant escapes, closes descriptors on completion/cancellation, and does not change an active scan's disk throttling policy. Dataless-file materialization stays disabled. Non-Darwin Unix streams bounded ReadDir batches. Invalid UTF-8 entry names count as unreadable rather than becoming another actionable filename.

The visitor retains selected entries only; the directory endpoint maintains a bounded heap of at most 5,000 matches. The existing compact tree's `Children` operation still materializes/sorts stored child IDs, so this is **not a constant-memory claim for every directory operation**. The scan tree continues aggregating regular files below 1 MiB of allocated space. Large files/folders retain scan-time metadata; newly found non-small entries trigger a rescan notice. Fatal read errors fail visibly rather than returning an empty success.

`alloc` is disk allocation, not logical file length. Reclaimable estimates exclude hard-linked/known shared blocks. Planning reads metadata once per selected parent, retains only selected estimates, verifies their fresh identity/stamp and propagates cancellation before registering a review. Unchecked estimates explicitly count as zero. Existing protection, scanned-root, cloud/mount and execution-time identity checks remain. A changed-after-review small file was refused and left intact. These bounded tests do not certify the absence of all filesystem races or security defects.

## Validation

- Full Go suite: **461 top-level tests passed**, three skipped, 29 packages passed. Subtests are not counted again.
- Race suite: **234 top-level tests passed** across walk, clean, app and server; two skipped.
- Native: **177 XCTest cases + 12 Swift Testing functions passed**. Parameterized argument cases are not added again.
- Web: **73 tests passed**; typecheck and production build passed; generated API types match the additive contract.
- Both final packaged native integration and packaged handoff smoke flows passed. Candidate and private QA-copy strict signatures passed. Exact helper SHA-256: `53beecb9025268d5d1b451874a6faae299ad6fa63c5e966e0504b46af44a86f2`.

Tests cover metadata without content-read permission; sparse logical/allocated differences; hard links and non-followed symlinks; replaced-root/descendant escapes; 9,000 streamed entries and mid-stream cancellation; mixed and tiny-only folders; Unicode/long names and query encoding; bounded results and search beyond the cap; missing/unreadable folders; change notices; small-file details/reveal; exact review estimates; cleanup/Undo totals and immutable published snapshots; cancellation without a hidden review; changed-file execution refusal; stale native menu actions; bulk Space/range selection; native action disablement; and callback-owner release while the native view remains retained.

## Real native window observations

The generated fixture had **2,224 files**, including 2,102 in Tiny, 120 folder rows in Folders and a two-folder sibling. The native List initially reported 2,000 of 2,102 matches. Typing `tiny-2100` found that file beyond the default cap; Show more displayed all 2,102. A Unicode small file opened its actual details with Return and showed 4 KB allocated space. Folder double-click and Return did not create cleanup choices. Checkbox, Space, Shift range and a two-item context action worked; deliberate choices persisted across folders.

The long-folder scrollbar value remained exactly **0.2971639950678175** with Folder 033 at the same visible position after visiting the short sibling and returning through an asynchronous metadata load. Native cleanup reviewed three generated files as 12 KB, moved all three to Trash with zero failures, and updated Tiny from **2,102 → 2,099** files. Three native Put back actions restored **2,102** and the global count returned from 2,555 to 2,558. All 2,224 fixture file hashes matched afterward; the original QA installer hash was unchanged.

The fixture was then verified and removed (9,109,504 allocated bytes), and an explicit full scan refreshed the private QA home. Light appearance and the previous Large files / 1 MB+ / Any age preference were preserved/restored. QA and its owned helper exited normally; legacy and Preview processes stayed running. Owned build cleanup is recorded in [the evidence record](native-browse-small-files.json).

Twenty sequential warm loopback requests after one warm-up observed a 7.672 ms median / 11.074 ms p95 for the bounded 2,000-row response and a 3.473 ms median / 4.115 ms p95 for a specific-name search across 2,102 entries. This is a finite private metadata observation, **not a speedup against the prior API, cold scan benchmark, frame-rate measurement or zero-leak claim**. Exact samples and payload sizes are in the evidence record.

## Failed checks and open work

The new changed-file test initially expected `failed`; execution correctly reported `refused` and kept the changed bytes. Its assertion now checks that actual safety outcome.

An existing partial-result test also intermittently missed a just-created parent folder in a default incremental scan: a focused race repetition failed **2 of 15 runs**. That test now explicitly fully scans its receipt-failure fixture. This isolates receipt behavior; it does not fix or dismiss the incremental freshness issue. [The follow-up scope](../NATIVE-BROWSE-COVERAGE.md) records it as open, along with the fixed-size sparse detail sheet, review-popover transition boundary and cache-budget/memory attribution work. The broad native quality and functional-coverage goal remains active.
