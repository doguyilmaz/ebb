# Current disk capacity, separate from scan results

## Observed problem

During isolated build329 QA, Storage/footer still showed 4.06 GB free and a low-space warning from the saved 10:17 scan while the host filesystem had roughly 35–38 GiB free. `/volume` returns the saved scan breakdown. Presenting it as current capacity was misleading even though the scan itself was intact.

## Change

An authenticated `/api/v1/volume/current?scan=<id>` read obtains filesystem counters from an open directory descriptor. The descriptor's device FSEvents history UUID must match the scan; missing/reset identity, missing root, final-component symlink and retired scan identity fail closed. The current read does not enumerate contents, run diskutil/tmutil, rescan, or change saved `/volume` accounting or history.

The native capacity summary, footer and expanded disk details observe a small independent capacity state. The existing ten-second connection heartbeat, activation and explicit refresh fetch readings. A scan or connection change retires in-flight results. Failed status/capacity reads fall back to explicitly labelled scan-time values. Scan coverage retains its own date and recorded quantities; current free/used/capacity never overwrite file totals.

A regression test caught a validation bug before delivery: the existing display-oriented timestamp helper substitutes the current time for invalid input. Capacity validation now uses optional date parsing instead. Other callers' fallback behavior is unchanged.

## Verification

Focused native verification passed 34 tests with zero failures (5.250 seconds), including 18 workspace-refresh tests. The broad native run executed 584 XCTest cases (two optional fixture skips) and 235 Swift Testing functions. It found one failing test function with 12 assertions: the older `ExplorerPendingLayoutTests` mounted `ExpandedExplorerChart` alone, although build329 had moved opening feedback into its parent `ExpandedChartPane`. All other tests passed. The fixture now mounts the actual expanded pane; the same opening-label, control-pixel and chart/scroll-geometry assertions remain. The corrected pending-layout and expanded-breadcrumb tests both passed (20.805 seconds). No production source changed after the broad run. Prepared **0.8.84 /330**, source `6d83cbeac19083a4bf15802e5b5afc6984e38457`. Candidate/QA/normal-target strict deep signature checks passed; all 338 existing distribution files retained identical hashes. [Package and live evidence](native-current-capacity.json).

Live isolated QA showed 29.25 GB available, subsequently 29.18 GB, without starting a scan. Expanded details showed capacity checked at 11:50 and scan coverage at 10:17; 356 files / 163 MB remained unchanged. Escape returned to the landing without an outer scroll or observed layout shift. The first Command-Q did not quit; the native Quit menu succeeded, followed by process-level confirmation that the QA app/helper were closed. No user files were removed, service changed or permissions granted. These settled observations do not prove frame-rate/trackpad smoothness.

Mounted renders (not packaged-app live screenshots): [current light](images/capacity330-current-light.png), [scan-time dark](images/capacity330-snapshot-dark.png). Both were inspected for readable labels, capacity/scan distinction and unchanged landing geometry.

Backend evidence already completed for the unchanged backend source:

- `go test -race ./internal/volume ./internal/server ./internal/fsevents -run 'CurrentCapacity|EveryProtectedRoute|NeverScanned|UUID'`: volume/server passed. The FSEvents package had no matching tests in this selection.
- `go test -race ./internal/fsevents`: passed separately, 3.383 seconds.
- Current-capacity tests check live counter invariants, unchanged saved scan, authentication, missing/retired scan identity, unavailable root, wrong/missing volume identity, final-component symlink and cancellation. They use owned temporary fixtures; no user removal is performed.
- Three 1,000-iteration read benchmarks on Apple M2 Pro: 368,101 / 203,505 / 506,556 ns/op; 208 bytes and three allocations per call. These are run means under concurrent compilation, not p95, physical frame-rate or a memory-leak proof.

Native verification includes late-result ordering, cancellation, invalidation, invalid dates/counters/scope, no workspace-wide capacity notifications, heartbeat/explicit-refresh failure, direct client replacement, and a held retired heartbeat returning either success or failure. Mounted light/dark landing checks retain the map frame and no outer scroll view while capacity changes; expanded details retain scan coverage separately.

## Limits and remaining goal

The full redesign remains active: stronger product-wide composition/branding, duplicate similarity and arbitrary unscanned scopes, complete Pearcleaner/Mole functionality and ownership investigation, cloud/external-media behavior, physical input/FPS/resource/leak validation and App Store feasibility remain open. This change is a correctness and refresh-lifecycle improvement, not acceptance of the design or full storage-provider support. The web UI retains its existing saved `/volume` contract.

## Finished artifact cleanup

Removed 1,018,433,536 allocated bytes of owned Swift debug/release intermediates, generated renders and reinstallable web dependencies/assets after preserving the candidate and selected evidence. All 2,237 source/evidence files and 344 distribution files retained identical hashes during cleanup. Shared caches and the isolated QA fixture remain. [Cleanup record](native-current-capacity-cleanup.json).
