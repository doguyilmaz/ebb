# Recorded-file search — 0.8.2 / 246

Date: 2026-11-14. Same `feat/native-workspace` checkout; no worktree. Final local package: `dist/native-refined/ebb Refined.app`.

## Reproduced problem and correction

`App.Search` collected only the first 100,000 name matches and sorted those IDs by allocated bytes. The new regression placed a larger match after that cutoff; the old implementation returned a smaller early file. It failed before the fix and passes afterward.

`Tree.FindLargest` now visits attached entries and retains a bounded heap of the requested number of matches. Final ordering is descending allocated bytes with stable scan-ID ties. It accesses arena sizes under one read lock, avoiding repeated `Node`/name creation and locking inside a large comparator sort. A query-owned lowercasing buffer replaces a new allocation for every filename. Simple Unicode lowercasing and case-sensitive glob semantics remain compatible with the old matcher; a single star between literal prefix/suffix bytes has a fast path. Complex bracket, escape and rune patterns keep `path.Match` behavior.

HTTP and local MCP pass their request context into the search. CLI `find` uses the same traversal and its command context, and ranks exact allocated bytes instead of values rounded down to KiB. Cancellation is checked before work and periodically during traversal; canceled searches return no partial selection. Detached subtrees are skipped before compaction.

## Measured warm-search cost

Apple M2 Pro, Darwin arm64, Go 1.26.11. One million stored files in a flat synthetic arena; 30 returned items; five samples per query; 200 ms benchmark runs. Medians:

| Query | Before | After | Allocated bytes/call, before → after |
| --- | ---: | ---: | ---: |
| Common substring | 118.59 ms | 25.68 ms | 92,360,216 → 11,032 |
| Rare substring | 46.93 ms | 31.51 ms | 24,001,224 → 1,409 |
| No match | 39.92 ms | 25.59 ms | 24,001,032 → 1,216 |
| Single-star glob | 135.29 ms | 10.38 ms | 89,960,216 → 10,984 |

The new common/glob search covers every matching entry. The old implementation stopped at 100,000 matches and could return the wrong largest files. Rare and missing queries already traversed the full million entries before the change.

These are warm `App.Search` measurements, not physical scan times, end-to-end native latency, frame rate or retained-memory measurements. Setup, tree loading and first-use sharing accounting are excluded. Benchmark findings/notes/shared blocks are empty; notes and metadata preservation have separate tests. Raw samples and exact queries are in [the machine-readable record](native-file-search-performance.json).

## Verification

Eleven new root tests cover the late largest match, full-sort equivalence across queries/limits, Unicode and invalid UTF-8 lowercasing, simple/complex glob fallback, stable ties, detached entries, cancellation before/during traversal, adapter context forwarding, note/empty-array preservation and exact-byte CLI ranking.

The full Go run passed **387 root tests** across 28 tested packages; five packages have no tests. Three opt-in native-comparison tests were skipped. Focused race checks passed **155 root tests** in tree/app/server/CLI/MCP; one opt-in comparison was skipped. `go vet ./...` passed. These are root test counts, excluding subtest inflation.

No Swift or web source changed, so their full suites were not repeated. The final packaged helper passed the native integration smoke, including real local HTTP scan/search/details, inventories/charts, reviewed Trash, app-data-only removal/undo and verified duplicate removal/undo fixtures. Both app bundles passed strict signature verification.

Live native QA used the existing isolated 318-file sample scan. `TRIP` found both movie files; `*.mov` retained those two results; Down + Return opened the exact `Desktop/old/trip copy.mov` detail. Settings reported Engine `0.8.2`. QA remained Light and exited normally; the user's Preview stayed running. No real scan, cleanup or host maintenance ran. Million-entry correctness/performance is established by synthetic engine fixtures, not this small visual check.

## Remaining boundaries

The shared cold `Last` load and acquisition of a held tree lock are not newly interruptible. Traversal checks provide cooperative cancellation, not a wall-clock deadline. Complex glob latency, real-disk cold loads, extensive findings/shared-block metadata and UI frame timing are not benchmarked here. Per-call allocation reductions do not prove absence of memory leaks.

The installed `0.1.6` service was preserved. These fixes are verified in the new packaged/owned helper; an ordinary candidate attached to the old service retains that service's implementation. Atomic service handoff remains tracked, along with the wider product goal, in [the coverage ledger](../NATIVE-COVERAGE.md).

Build 480 measures and improves warm compound pattern queries. [Paired results and correctness checks](native-glob-search-480.md).
