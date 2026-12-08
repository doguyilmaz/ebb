# Overnight development — 13 November 2026

Starting revision: `80f09d9`, branch `feat/native-polish`. Preserve the 0.3.0 comparison package and existing running user apps/services. Destructive verification uses generated disposable data only. The sidebar report from the previous turn was for another project; it is not an ebb defect.

## Work plan

1. Verify scan/snapshot publication and cancellation behavior, including readers already holding a scan result.
2. Verify cleanup/restore receipts, identity and collision handling.
3. Exercise native page loading, delayed/error responses and stale-data handling.
4. Inspect layout/scroll stability, chart interaction and performance with representative fixtures.
5. Run relevant regressions and native integration/UI checks; record measurements and release limits before packaging.

## Candidate ledger

| Candidate | Evidence / current status |
| --- | --- |
| Incremental scan edits the tree returned by `Last` before metadata is committed | Reproduced before commit and through an already-held response. Fixed by independent working trees and publish-after-save for incremental scan, cleanup and restore. Cancellation retains the original snapshot and retries the changed paths. Focused Go tests pass. |
| Old Trash receipt can refer to a different item after a Trash name is reused | Reproduced: an old receipt moved an unrelated replacement into the original path. Final Trash entry identity is now recorded and verified, and macOS/Linux moves refuse destination replacement atomically. Old receipts require manual Finder restore. Focused tests pass; API type generation, web/native compatibility and isolated native Trash/restore checks passed. |
| Abandoned folder navigation can leave a pending destination | Reproduced pending folder state surviving a switch to a cached page, then reopening the wrong request. Section changes now cancel and invalidate the old load immediately and clear the pending folder. Cancellation propagates to the page task; late errors also require the current request and section. Controlled-response regression passes. |

## Validation policy

Treat source suspicions as candidates. Confirm behavior with a minimal generated fixture or controlled response before describing a defect. Keep performance, data correctness and visual observations separate. Do not claim universal coverage or frame smoothness from unit tests.

## Working tree cost

`BenchmarkWorkingCopy1M`, Apple M2 Pro, 1,101,001 synthetic nodes, three five-iteration runs: 6.863 / 4.717 / 3.572 ms per copy, 93,954,720–93,954,723 allocated bytes, 21 allocations. This is a warm arena-copy microbenchmark, not end-to-end scan time or peak process RSS. The temporary memory cost is intentional: a reader must retain stable node IDs while the next result is edited.

## Additional confirmed fixes

- Cleanup left `Meta.Scanned`, `Meta.Files` and `Volume.Scanned` at pre-cleanup values. A generated cache deletion reproduced the mismatch. Working metadata now follows the published tree, so status-only reconciliation can also observe the changed totals. Physical free-space values still describe the scan, not a new disk measurement.
- Overview waited for optional `/history/diff` before publishing any usable dashboard data. A deliberately held comparison blocked volume, map and ages before the fix. Core dashboard data now publishes first; the comparison card shows its own waiting text. The same controlled-response test passes without releasing history.

- Large-file filtering left `filesLoading` true after cancelling a request. Returning to the previously cached filter skipped its reload, leaving the table disabled. The extracted request owner retains a generation token, clears only its own loading state on cancellation, and rejects superseded results. The reproduced cached-filter regression passes in the release Swift suite. Reset also clears per-folder table positions for the old scan root.

## Native interaction review

| Before | After | Why |
| --- | --- | --- |
| An optional history comparison held the entire overview on its loading screen | Capacity, map, ages and cleanup data appear before history; only the comparison card waits | Useful content should not depend on an optional disk lookup |
| A pending folder survived navigation to a cached page | Section changes cancel the request immediately and clear its opening status | Navigation intent and the displayed status stay aligned |
| Cancelling a large-file filter could leave the cached table disabled | Request ownership clears loading on cancellation without clearing a newer request | Repeated filter/navigation actions remain usable |
| Every historical Trash receipt offered automatic Put back | Verified receipts offer Put back; older receipts offer Show in Trash in native Activity | A name alone cannot identify the file that was originally removed |

## Live native QA

Isolated ad-hoc signed QA app, engine `0.3.1`, `EBB_SANDBOX=1`, port 47437, generated SampleDisk with 175,074 files. Through the native UI: deselected Sketchpad container/preferences, reviewed a one-item plan, trashed only `Applications/Sketchpad.app`, verified deselected files remained, and restored the bundle through Activity. Receipt had a final Trash identity. File count changed to 175,072 after removal and returned to 175,074 after restore. Shared Notely/group-container entries remained locked and unselected.

Sunburst opened Library while expanded within the pane; Escape restored the normal layout and retained that folder. Native List and Files switched correctly; 1 MB filter returned four fixture files. Scan again completed and retained the open Library view. Dark appearance at the minimum 1200-point window was visually inspected. These are interaction observations, not an instrumented FPS guarantee.

The live table review found numeric counts too close to dates. Dates now have a larger leading inset, and header drawing, hit testing and accessibility frames use actual AppKit coordinate conversion rather than a fixed horizontal offset. Column resizing updates header accessibility geometry.

The follow-up root-change regression reproduced old app-removal choices, findings, age buckets and reclaimable figures remaining in memory after accepting a different scanned root. These root-specific values now clear together before loading the new scan. A separate regression reproduced the previous history comparison remaining attached to a newly accepted snapshot; a changed snapshot identity now clears it before reload. Same-root navigation still retains the presented folder during ordinary loading.

## Verification record

- Full Go suite: 383 tests passed across 33 packages.
- Race detector: 209 tests passed across app, clean, tree, server and walk.
- `go vet ./...`: passed.
- Web TypeScript check, 70 Bun tests and production Vite build: passed.
- Native integration smoke: passed against a fresh disposable home, including process ownership, scan/visualization/query contracts, approval refusal, Trash/undo, duplicates, settings and event stream.
- The first broad Go runs overlapped Vite rebuilding its embedded asset directory and failed compilation on temporarily missing embedded files. Those runs were invalid build ordering; all Go checks were repeated after the web build completed and passed.
- Regression failures were observed before the corresponding fixes: published tree mutation, reused Trash receipt, old cleanup totals, abandoned pending navigation, optional history blocking the overview, cancelled filter disabling a cached table, previous-root results and previous-snapshot comparison.

- Final Swift release suite: 52 tests passed.
- Final native package: `dist/native-preview/ebb Preview.app`, `0.3.1` / integer build `197`, code revision `fd835ea`. SwiftUI/AppKit payload matches the visually checked build 196 after signature metadata is removed from temporary comparison copies. Both production executables declare macOS 12.0; actual execution was on this Mac, not macOS 12. Strict deep ad-hoc signature verification passed.

Folder totals were also reproduced as stale after adding a directory incrementally or removing one during cleanup. All published scan/cleanup/restore metadata now counts the attached directories in the resulting tree, including the root and visible unreadable/ignored/mounted entries. Live progress continues to count directory work separately. The count routine does not allocate node-name strings or count detached subtrees.

Raw measurements: [native-overnight-2026-11-13.json](benchmarks/native-overnight-2026-11-13.json). The final benchmarks were run after the build and broad tests completed, with 10 iterations per run and 1,101,001 nodes: working copy 4.451 / 3.304 / 3.266 ms and about 93,954,720 bytes per operation; directory count 1.207 / 1.229 / 1.216 ms, 12,920 bytes and 11 allocations per operation. These are warm synthetic microbenchmarks on Apple M2 Pro.

## Package comparison and limits

- Current Preview: `dist/native-preview/ebb Preview.app`, `0.3.1` / `197`.
- Preserved previous Preview: `dist/native-preview-194/ebb Preview.app`, `0.3.0` / `194`.
- Preserved Studio baseline: `dist/native-studio/ebb Studio.app`, `0.2.0` / `193`; branch `compare/native-studio-193`.
- Final light-theme table review checked date spacing, native column-header sorting and scrolling with fixed headings. The isolated QA application was closed afterward; all demo bundles/data used in the native removal check were restored.
- The installed shared engine remains `0.1.6` and was not restarted. Engine-side fixes require using the updated bundled helper; the new UI continues to reuse an already-running service and blocks selective removal when its capability is missing.
- This is a bounded maintenance/review pass, not a claim that every screen, storage configuration or failure mode is covered. Cross-process configuration/history/two-file snapshot transactions, actual macOS 12 execution, distribution notarization, universal packaging and instrumented frame pacing remain outside this pass. No whole-engine Swift rewrite was justified by these measurements.
