# Exact duplicate search allocation and runtime

Build **0.8.559 / 805** records a compact first candidate for a logical size. It creates a match group and builds file paths when a second eligible file has that size. Each content worker reuses one read buffer during its pass. A pass starts up to four workers, capped by its number of candidates. These changes preserve the sample and full SHA-256 reads, thresholds, file stamps, parent proofs and keeper ordering.

## Allocation and search stages

The 804 and 805 source test binaries ran seven alternating measured pairs after one warmup each. The Go 1.26.11 runs used four logical processors on an Apple M2 Pro. MB in the table represents decimal bytes allocated over one call. The saved-tree cases supply fixture digests and isolate candidate collection. The APFS cases use the real folder matching reader and verify the full expected SHA-256 and exact copy count on each iteration. Folder inventory creation sits outside those benchmark iterations.

| Workload | Time 804 → 805, median | Time range 804 → 805 | Allocation 804 → 805 |
| --- | ---: | ---: | ---: |
| 250,000 eligible distinct sizes, wide | 30.55 → 14.44 ms | 29.44–32.99 → 14.28–14.96 ms | 61.98 → 27.96 MB |
| 250,000 eligible distinct sizes, 50,000 folders | 35.40 → 18.63 ms | 34.59–37.05 → 18.40–19.17 ms | 62.78 → 28.76 MB |
| 96 same-size files, two exact copies | 10.89 → 10.58 ms | 10.72–11.51 → 10.50–11.02 ms | 9.89 → 3.86 MB |
| 48 same-size exact copies, full hashes | 17.91 → 14.95 ms | 17.49–18.95 → 14.55–18.01 ms | 54.96 → 5.94 MB |
| 250,000 below the threshold, wide | 0.951 → 0.975 ms | 0.942–0.963 → 0.965–0.979 ms | 2,800 → 2,208 bytes |
| 250,000 below the threshold, 50,000 folders | 2.83 → 2.83 ms | 2.82–2.88 → 2.79–2.88 ms | 802,720 → 802,128 bytes |

Both tree layouts include two known matches. The eligible wide case fell from 252,117 to 2,112 allocations per search. The below-threshold wide case took an additional 24 microseconds at the median. The many-folder control was steady and the APFS timing ranges overlap. These allocations describe work done by the Go allocator across a call. Process peak or settled memory requires the separate packaged observations.

[Paired source data](../../dist/native/Comparisons/804-805/source-measurement.json)

## Signed helper resources

Seven alternating 804/805 pairs followed one warmup per version. A fresh helper searched the same local APFS folder through the private API each time. The fixture has 2,243 files, including 192 one-MiB clips. Of those, 48 are exact copies and 16 more match the first and last samples but differ in the middle. Each run verified exactly 64 full hashes, the same 48 copy paths, the full expected SHA-256 and each returned file's identity. A second request used a 48 KiB reference and verified its exact copy group separately. All 2,243 file fingerprints matched after the run. Every helper exited, and neither search created a global disk scan.

| Packaged observation | Median 804 → 805 | Range 804 → 805 |
| --- | ---: | ---: |
| End-to-end private API time | 52.33 → 40.14 ms | 50.37–73.61 → 39.06–42.89 ms |
| Inventory | 4.11 → 4.09 ms | 3.72–4.39 → 4.05–4.53 ms |
| Matching | 46.48 → 34.04 ms | 44.65–68.34 → 33.23–37.36 ms |
| Helper CPU | 169.46 → 140.20 ms | 168.74–192.42 → 135.16–146.83 ms |
| Lifetime peak physical footprint through the broad search | 16.09 → 12.84 MiB | 14.69–18.27 → 12.66–13.59 MiB |

End-to-end time, matching time, helper CPU and lifetime peak were lower in all seven measured pairs. macOS attributed zero bytes of disk I/O in either version under the warm-cache conditions. These data leave cold-cache disk I/O and display pacing open. The small-reference request was validated after the measured window.

For a packaged rerun, pass the two `Contents/Helpers/ebb` executables, a new output JSON path and `--repetitions 7` to `python3 -B scripts/native-folder-content-benchmark.py`. The script creates and removes its own fixture. For the two source workloads, use `go test ./internal/dupes -run '^$' -bench 'Benchmark(SavedScanCandidates|FolderContent)$' -benchmem` on each source revision with `GOMAXPROCS=4`.

[Paired packaged data](../../dist/native/Comparisons/804-805/helper-measurement.json) · [Comparison charts](../../dist/native/Comparisons/804-805/measurement.html)

## Correctness and native integration

All 30 Go test packages passed, along with full race suites for `dupes`, `app` and `server`. They cover same-size files with different contents, sample boundaries with reused buffers, cancellation, reference retention and unchanged folder review proofs. Three additional scripted pairs verified file change time and mode as well as the identity and digest fields in the measured series. Their observations are kept separately because native test compilation was running. [Harness validation](../../dist/native/Comparisons/804-805/harness-validation.json)

Both bundles passed strict local signature checks. The focused native run passed 30 cases and skipped the opt-in real-helper integration. That integration then passed against both signed helpers. The native store verified guarded PNG and PDF previews, linked PDF pages, the exact kept copy, the reviewed Trash target, exact recovery and the absence of a global scan. Seven additional packaged 805 checks cover bound saved scans, exact reviews and scope recovery. These native checks exercise the store and mounted components. Live foreground presentation, cold disk I/O and energy remain open. [804 native store](../../dist/native/Comparisons/804-805/store-804.json) · [805 native store](../../dist/native/Comparisons/804-805/store-805.json)
