# Saving an unchanged scan

Build **0.8.286 /532** retains the previously saved tree when a change check reuses the same immutable tree and its private, regular state file still matches the recorded identity, size and modification time. The check still validates the source and computes current findings, volume information, metadata and history. A scan that changes the tree uses the full writer. Missing, modified, replaced, aliased and incorrectly permissioned tree files are written again from the verified result.

The tree format is unchanged. A fresh reader loads the same tree with the new scan metadata. The regression on the previous code failed because it unconditionally rewrote the saved tree even with zero changed folders.

## Baseline profile

One profiled full scan of a generated 144,000-file APFS fixture spent 85% of sampled CPU in the native directory reader, including 60% in directory opens. It walked 18,101 directories in 292 ms and reported no errors. This change reduces the later cost of a verified unchanged refresh. Full-scan directory opens remain a separate performance target.

## Paired release measurements

Builds 531 and 532 each took a full scan of the same generated APFS fixtures before the measured requests. The helper watchers reached a ready, empty change set. One warm-up and seven measured pairs alternated the helpers through the native `/storage/scans` endpoint. Wall time ends when the new result is available through `/status`. The CPU column covers all eight unchanged requests, including the warm-up, using the helper process CPU counter.

| Fixture | Median wall time, 531 → 532 | Helper CPU, 531 → 532 |
| --- | ---: | ---: |
| 18,101 directories, 144,000 files, 122 KiB saved tree | 94.2 → 45.9 ms | 0.17 → 0.12 s |
| 57,841 directories, 57,600 files, 2.36 MiB saved tree | 98.9 → 57.5 ms | 0.61 → 0.17 s |

| Fixture and build | Seven wall samples in ms |
| --- | --- |
| 144,000 files, 531 | 94.2, 63.2, 102.8, 63.2, 100.2, 44.9, 105.7 |
| 144,000 files, 532 | 45.9, 97.0, 43.6, 93.2, 43.3, 108.7, 41.2 |
| 57,600 files, 531 | 191.4, 97.7, 91.2, 98.3, 98.9, 152.5, 181.5 |
| 57,600 files, 532 | 40.9, 99.2, 43.6, 92.4, 28.9, 111.4, 57.5 |

Every request retained its selected root, filesystem identity, file and directory counts and allocated bytes. The tree content remained byte-identical within each helper's series. Build 531 replaced the tree inode on every request. Build 532 retained the inode on every request. Wall times include polling and vary across pairs. The results cover warm APFS metadata and a ready journal on one Apple M2 Pro.

The separate 540,001-node Go save benchmark measured median persistence time and allocated heap. Writing the full tree in the current build took 276.5 ms and 2.53 MB per operation. Reusing the unchanged tree took 3.67 ms and 3.98 KB. This measures the persistence stage, with no journal or detector work. Repeat with `go test ./internal/app -run '^$' -bench '^BenchmarkPersist(Scan|UnchangedScan)$' -benchmem -benchtime=650ms -count=5`.

## Correctness and recovery

- The mounted APFS follow-up used the signed 532 helper. It retained the unchanged tree, observed a controlled 4 KiB to 2 MiB file change, wrote a different tree with the new exact allocation and retained that tree on the next unchanged check. The selected identity held, payload bytes matched and the operation history stayed empty.
- The Go regressions verified a new snapshot ID and loadable history while keeping the tree file. A changed scan published a new tree. Missing, modified, replaced, symlinked and nonprivate stored files were recovered as private regular files. Cancellation and corrupt saved-state checks passed.
- All 30 Go test packages, `go vet ./...` and the app, server and state race suites passed. The packaged helper passed bound scan and replacement refusal, plus the isolated app inspection, review, Trash and Undo checks. Strict bundle signature verification passed. The prior app's executable, helper and Info.plist matched their original hashes.
