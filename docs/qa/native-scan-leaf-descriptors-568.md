# Native scan descriptor and allocation work

Build **0.8.322 / 568** closes a directory's read descriptor once its listing is complete when there are no traversable children. Branches can still hand an open parent descriptor to their children. The macOS bulk reader reuses the returned name-byte count in its existing scratch buffer, so each call can write to the same slot. Roots, permissions, mount and downloaded-content checks still go through the usual scan path.

## Profiling and controls

The first CPU profile sampled 1.58 CPU seconds on the 22,111-directory fixture. Relative directory opens accounted for 1.22 seconds (77%). A local experiment with final-component-only symlink refusal for direct children did not improve scan time. A separate comparison between three and four workers lowered CPU use in the two directory-heavy fixtures but increased median walk and wall time in all three fixtures. Build 568 retains the existing open flags and automatic worker count.

All fixtures ran on local APFS on an Apple M2 Pro with macOS 26.7.1. They use generated files and directories in an isolated home.

| Fixture | Directories | Files | Layout |
| --- | ---: | ---: | --- |
| Workspace | 22,111 | 88,000 | 110 groups of 200 projects, with four empty files per project |
| Wide | 44,001 | 0 | 44,000 empty directories directly under the root |
| File-heavy | 29 | 28,000 | 28 folders with 1,000 empty files each |

The signed CLI comparison uses 11 alternating measured pairs after one warm-up pair. Each command runs `scan ROOT --full --json` with `EBB_SANDBOX=1` and a distinct `EBB_HOME` per build. Wall time includes CLI launch and save. The reported walk time comes from the scan result, and process CPU and peak footprint come from `/usr/bin/time -lp`. The Go allocation benchmark uses `BenchmarkScanHome/bulk` plus `-benchmem -benchtime=3x` with `EBB_BENCH_ROOT` set to each of the same fixtures. The allocation result is the median of five processes per build.

## Signed helper results

Medians are shown as 567 → 568.

| Fixture | Walk | Wall time | CPU time | Peak footprint |
| --- | ---: | ---: | ---: | ---: |
| Workspace | 373.01 → 378.95 ms | 426.37 → 432.25 ms | 1.66 → 1.64 s | 20.14 → 19.92 MiB |
| Wide | 930.25 → 935.95 ms | 999.52 → 1,003.39 ms | 3.87 → 3.78 s | 33.66 → 32.27 MiB |
| File-heavy | 15.99 → 15.89 ms | 62.79 → 61.46 ms | 0.08 → 0.08 s | 12.38 → 11.97 MiB |

All three footprint and wall-time ranges overlap. For the wide fixture, the two wall-time ranges were 937–1,140 ms and 951–1,056 ms. Peak footprint ranged from 29.95–36.31 MiB and from 31.47–37.19 MiB. These measurements do not establish a consistent process speedup or a lower peak footprint.

## Go allocation results

| Fixture | Allocations per scan | Bytes allocated per scan | Walk benchmark |
| --- | ---: | ---: | ---: |
| Workspace | 156,065 → 90,102 (−42.3%) | 24,164,880 → 23,148,202 | 361 → 390 ms |
| Wide | 265,085 → 177,031 (−33.2%) | 73,153,074 → 71,340,042 | 905 → 939 ms |
| File-heavy | 512 → 420 (−18.0%) | 5,848,282 → 5,783,858 | 15.1 → 15.0 ms |

All five allocation-count pairs improved in each fixture. The workspace and wide median walk times increased in the Go benchmark. The two wall-time distributions in the signed helper comparison overlap. The change targets transient allocations and leaves parent descriptors available for children. Cold filesystem caches, other filesystems and whole-app resource use remain outside this measurement.

## Validation

- Each paired CLI scan reported the same file counts, directory counts, allocation, findings and problem counts. The full tree comparison matched every reachable node's attributes and child order for all three fixtures, ignoring parallel arena IDs.
- Native API full scans of those same three folders retained matching root identities and produced the same canonical tree digests. The packaged selection smoke also refused a replaced root and accepted an explicit fresh selection without changing either fixture's bytes.
- The new reader test exercises bound and unbound scans. It verifies that the parent descriptor stays available to open its child and the file-only child does not keep a descriptor in the result. Existing cancellation checks still pass.
- All 30 Go test packages passed. `go vet ./...` and the walk, app and server race tests passed. Strict signature verification passed on the prepared build. The four recorded checksums for build 567 matched.
- `EbbNativeSmoke` passed with the 568 helper and the normal sandbox path spelling, including exact Trash and Undo, duplicate keeper revalidation and concurrent launcher ownership. A custom run presented `/private/var` as the unbound scan root and Foundation derived child URLs beginning with `/var`. Both 567 and 568 reject the mixed-spelling child lookup as outside the scanned folder. The bound API comparison passed with the canonical `/private/var` fixture paths.
