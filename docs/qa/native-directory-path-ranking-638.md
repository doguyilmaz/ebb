# Reduce Browse directory allocations, build 638

Browse reuses the recorded parent path when ranking its immediate children. It builds a candidate path when the entry matches and its allocation can still place it within the response limit. The tie breaker remains the exact display path, including individual APFS firmlinks. Live enumeration still counts every entry and verifies the selected root before publishing the response. Notes, findings, allocated and reclaimable sizes, and protection are projected onto the selected rows through the existing code.

## Allocations in the helper

Apple M2 Pro, macOS 26.7.1, Go 1.26.11, GOMAXPROCS 4. Each benchmark creates its source, loads a saved tree and then times directory reads. The two binaries ran sequentially in five alternating pairs, with about 230 ms of timed work per case. These are medians of per-operation heap allocation and timing, measured in process on warmed local APFS metadata.

| Fixture and request | Heap bytes, 637 → 638 | Allocations, 637 → 638 | Time, 637 → 638 |
| --- | ---: | ---: | ---: |
| 12,000 recorded folders and 1,200 small files, first 120 | 12,902,761 → 7,142,902 | 98,782 → 50,783 | 26.92 → 17.70 ms |
| Same folder, first 5,000 | 22,930,560 → 17,170,736 | 139,551 → 91,552 | 37.75 → 30.65 ms |
| Same folder, matching names | 8,004,326 → 5,124,498 | 72,082 → 48,083 | 26.66 → 18.82 ms |
| 3,500 recorded folders and 7,000 small files, first 120 | 6,003,224 → 4,322,598 | 42,357 → 28,357 | 20.50 → 18.17 ms |
| 12,000 folded small files, first 120 | 3,670,595 → 3,670,768 | 24,334 → 24,335 | 28.91 → 25.27 ms |

The first case allocated 44.6% fewer bytes. A preliminary CPU profile attributed 2.41 of 2.82 sampled seconds in the directory method to the native bulk metadata bridge. The in-process timing of the folded-file control also improved despite virtually identical allocation, so the signed HTTP measurements below give the stronger end-to-end comparison. The allocation measurements include the live read and the result, and are per-operation rather than resident memory.

Reproduce the workload with `go test ./internal/app -run '^$' -bench '^BenchmarkWideDirectory$' -benchtime=230ms -benchmem`. The benchmark code can be run with the previous directory implementation from `70ee920` through a Go overlay to build a matching baseline binary.

## Paired packaged HTTP reads

The signed helpers used byte-identical saved scan files and the same bound APFS source. Two untimed rounds warmed both helpers. Fifteen measured pairs per case alternated the first helper while retaining both processes. The timer includes loopback transport and JSON decoding. Before this run, seven additional pairs repeated the comparison with fresh helper processes. All responses in both runs matched.

| Request | Median 637 | Median 638 | Median paired change |
| --- | ---: | ---: | ---: |
| Ordinary folder, 120 rows | 2.02 ms | 1.94 ms | +0.09 ms |
| Recorded-folder-heavy, 120 rows | 27.08 ms | 22.82 ms | −4.89 ms |
| Recorded-folder-heavy, 5,000 rows | 49.95 ms | 44.90 ms | −5.36 ms |
| Recorded-folder-heavy, Latin search | 24.44 ms | 22.96 ms | −2.75 ms |
| Recorded-folder-heavy, Unicode search | 22.73 ms | 21.66 ms | −1.18 ms |
| Recorded-folder-heavy, no matches | 19.86 ms | 20.63 ms | −0.59 ms |
| Mixed folder, 120 rows | 24.77 ms | 23.12 ms | −1.64 ms |
| Mixed folder, after-scan changes | 21.51 ms | 20.65 ms | 0.00 ms |
| Folded small files, 120 rows | 29.00 ms | 29.36 ms | +0.79 ms |

The 15 stored-folder 120-row samples ranged from 25.92 to 46.24 ms for 637 and 19.74 to 28.91 ms for 638. The fresh-process median for the same request was 23.65 to 22.08 ms. The ordinary, changed-entry and folded-file controls varied across the two runs. Cold OS caches, peak footprint and desktop frame timing require separate measurements.

## Correctness and package

- All 396 measured HTTP reads matched their paired results. The mixed source included a removed recorded folder, a new folder, a symlink and a hard link added after the scan. Both helpers returned the same exact paths and change counts, and the hard link remained zero reclaimable bytes with its payload intact. The saved scan ID and `last.tree` and `last.json` digests matched after the reads.
- The directory regression checks immediate firmlinks and ordinary siblings against the saved tree's displayed paths at limits of 1, 2 and 4. Existing tests exercise Unicode search, zero reclaimable bytes, retained notes and protection, cancellation and unavailable locations.
- All 30 Go test packages passed on the standard macOS temp path. `go vet ./...` and the race suites for app, server and walk passed. The initial run used a forced `/private/tmp` fixture root. A path-spelling assertion from an existing test reproduced under that override in both the 637 and 638 test binaries.
- Build 638 passed strict signature verification, the five bound-scan checks and the full native integration runner against the packaged helper. The integration used a disposable Demo home and exercised file queries, review, Trash, exact-byte undo and concurrent helper ownership. Build 637's app executable, helper and bundle metadata matched their recorded checksums.
