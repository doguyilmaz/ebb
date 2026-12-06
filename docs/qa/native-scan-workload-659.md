# Signed helper scan and file-operation measurements

Builds 657 and 659 ran on the same Mac14,9 with macOS 26.7.1 and 32 GiB RAM. The Mac was on AC power at the start. Each layout used a generated local APFS tree with 55,032 files and 16 exact duplicate pairs. Five alternating pairs followed one warmup per build and layout. The full scan started a fresh helper process with warm OS caches. Later stages called a new local helper over its normal API. The three layouts put the data in 279 folders, 5,779 folders including 20 levels per branch, and 55,279 folders with one small file per leaf.

| Median full scan and save | 279 folders, 657 → 659 | 5,779 folders, 657 → 659 | 55,279 folders, 657 → 659 |
| --- | ---: | ---: | ---: |
| Wall time | 85.2 → 83.2 ms | 164.9 → 161.3 ms | 959.7 → 945.4 ms |
| Files per second | 645,690 → 661,495 | 333,690 → 341,215 | 57,340 → 58,212 |
| Process CPU time | 0.16 → 0.15 s | 0.52 → 0.50 s | 3.90 → 3.83 s |
| Peak RSS | 27.41 → 27.39 MiB | 31.20 → 31.42 MiB | 44.50 → 44.58 MiB |
| Peak physical footprint | 12.25 → 12.14 MiB | 15.80 → 16.19 MiB | 28.91 → 28.36 MiB |

The layout dominated the scan time on this fixture. Build 659 spent a median 886.9 ms in the wide filesystem walk. Its full-scan ranges were 75–91 ms, 158–252 ms and 929–970 ms. The two builds' ranges overlap in all three layouts, and this checkpoint changes Apps Updates. The measurements establish the current workload cost. macOS `time -lp` reported zero block input and output operations in all measured scans. The counters count operations and leave byte-level physical I/O unmeasured.

| Median API stage | 279 folders, 657 → 659 | 5,779 folders, 657 → 659 | 55,279 folders, 657 → 659 |
| --- | ---: | ---: | ---: |
| Refresh with no writes between scans | 185.9 → 191.7 ms | 215.9 → 204.6 ms | 231.8 → 226.4 ms |
| Exact duplicate search | 20.7 → 21.1 ms | 20.2 → 19.6 ms | 26.5 → 25.8 ms |
| Review 16 extras | 2.52 → 2.87 ms | 3.01 → 2.71 ms | 2.55 → 2.49 ms |
| Move 16 extras to fixture Trash | 22.0 → 21.3 ms | 22.1 → 23.0 ms | 31.1 → 30.9 ms |
| Restore one extra | 11.0 → 10.4 ms | 10.1 → 9.4 ms | 19.4 → 19.9 ms |

All 30 measured refreshes were incremental. They relisted folders and replaced the saved tree even though the fixture did not change between the two scans. Build 659 relisted 18, 350 and 1,217 folders, respectively. This covers the replay after restarting the helper. A settled change check with zero folders relisted has separate costs. Every refresh preserved the reported file and directory totals, allocation and every reachable saved node field after normalizing transient arena IDs. This comparison includes the directory summaries that represent small files. The harness also passed an equal-total rename check and rejected a truncated tree.

Each cycle checked the exact 16 copy groups, reviewed paths, receipts and destination scope under the generated home. All keepers survived, all moved copies returned from the fixture Trash, and the contents of both copies matched their original SHA-256. On 659 the final helper state occupied a median of 20.9, 63.5 and 338.1 KiB of logical file length after restore. Run `python3 scripts/native-workload-benchmark.py BASELINE_HELPER CANDIDATE_HELPER OUTPUT --layout files`, then repeat with `deep` and `folders`. The harness uses the repo's Go toolchain to validate its saved fixtures.

## Change check on a selected folder

Eight alternating pairs used two live helpers and the same selected 24,000-folder root. Both verified the captured root identity, relisted exactly one folder and reported the exact on-disk allocation of the edited file. Both also retained the same saved counts and changed file entry. The edited bytes matched the fixture digest. Each build went first four times. Times include the local API round trip and polling for the published result.

| Position after the same file edit | Build 657 median (range) | Build 659 median (range) |
| --- | ---: | ---: |
| First helper to refresh | 119.5 ms (96.7–141.0) | 98.5 ms (76.8–132.2) |
| Second helper to refresh | 47.3 ms (40.1–59.9) | 52.3 ms (39.8–60.7) |

The first request took longer on every pair. The measured incremental walk was below 2 ms every time. The remaining interval includes journal synchronization, API polling and publication. A single-helper cold and steady-state control is needed to attribute the order effect and measure each interval. Reproduce with `python3 scripts/native-bound-refresh-benchmark.py BASELINE_HELPER CANDIDATE_HELPER OUTPUT --both-incremental --repetitions 8`.

These runs cover local APFS, sandboxed Trash and the warm-cache helper path. Native Finder Trash, cloud and external volumes, byte-level disk I/O, per-stage helper resources and sustained repetitions remain separate checks. [Raw measurements](native-scan-workload-659.json).

## Test verification

All 30 Go test packages passed with the default macOS temporary directory. The app package also passed without cached test results. A separate suite run used a directory under `/private/tmp` and exposed raw path comparisons in app test fixtures. Several assertions queried the displayed path directly in a tree indexed by its APFS data-volume path. The fixture reports show the expected count increases in the affected scan cases.

The explicit `/System/Volumes/Data/private/tmp` spelling of the same generated directory exposed a separate change-delivery problem. All 30 immediate scan trials opened the newly created folder after falling back to a full scan. Each waited about five seconds for change confirmation, and a raw path inside `/System` remained protected in review. `TestFenceConfirmsReadonlyRootWithoutWritingIntoItAndCleansUp` passed in 0.21 s with the display path and failed at its three-second deadline with the data-volume spelling. This isolates the additional delay to the native change boundary. The normal-path results above retain their own scope.

To reproduce the focused comparison, set `TMPDIR` first to an owned directory under `/private/tmp` and then to the data-volume spelling of that same directory. Run `go test -count=1 -v ./internal/fsevents -run '^TestFenceConfirmsReadonlyRootWithoutWritingIntoItAndCleansUp$'` for each spelling.
