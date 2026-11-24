# Native file workload

Build 454 writes each saved tree column into the existing buffered writer. The previous implementation allocated an encoded copy of each complete column before passing it to gzip. The saved tree version and little-endian column order are unchanged. Tests compare encoded column bytes against the earlier writer across awkward buffer boundaries, then load round trips with multibyte paths, signed times and shared blocks.

## Tree serialization

Apple M2 Pro, macOS 26.7.1, Go 1.26.11. Five samples per build after constructing the same synthetic tree. The destination was `io.Discard` and each run still performed the full gzip encoding. Allocations are cumulative Go heap bytes per save.

| Approximate nodes | Before median | After median | Before heap per save | After heap per save |
| --- | ---: | ---: | ---: | ---: |
| 55,000 | 10.20 ms | 9.78 ms | 6.70 MB | 2.26 MB |
| 1,100,000 | 190.80 ms | 184.06 ms | 90.41 MB | 2.26 MB |

Run `go test ./internal/tree -run '^$' -bench '^BenchmarkSave$' -benchmem -benchtime=750ms -count=5` on both revisions.

## Helper workload

Five paired attempts per workload using the signed 453 and 454 helpers, alternating order after a warm-up of each. Each full scan used a new helper process and a warm local APFS metadata cache. The following steps used the helper’s normal local API. Each fixture had 55,032 files and 16 unique exact pairs, with either 279 or 55,279 folders. Before executing, the script checked every proposed path and the Trash effect. Every chosen keeper stayed in place, and the restored pair contents matched their initial SHA-256 values.

| Stage, median | 279 folders, 453 → 454 | 55,279 folders, 453 → 454 |
| --- | ---: | ---: |
| Full scan including result save | 109.85 → 85.89 ms | 1,967.77 → 1,717.64 ms |
| Full scan process CPU | 0.23 → 0.25 s | 12.85 → 9.66 s |
| Full scan peak RSS | 30.18 → 30.18 MB | 52.12 → 52.89 MB |
| Unchanged incremental refresh | 196.60 → 206.11 ms | 230.29 → 326.73 ms |
| Exact duplicate search | 21.43 → 22.32 ms | 25.29 → 26.35 ms |
| Review 16 extras | 3.12 → 3.05 ms | 2.61 → 2.61 ms |
| Move 16 extras to Trash | 16.58 → 15.64 ms | 24.84 → 25.50 ms |
| Put one extra back | 9.08 → 9.27 ms | 19.39 → 19.71 ms |

The write-path improvement is the bounded heap allocation. Process RSS stayed close to the prior build on these fixtures. Much of the full-scan timing difference occurred in the unchanged filesystem walk, and the unchanged incremental samples varied substantially. The table establishes baseline measurements for follow-up. The median compressed file size is approximately 3.5 KB and 409 KB on the two fixtures respectively. Physical disk writes, cold filesystem caches, a changed incremental scan and sustained app idle usage require separate runs.

Reproduce with `python3 scripts/native-workload-benchmark.py BASELINE_HELPER CANDIDATE_HELPER /tmp/ebb-workload.json --layout folders`. The files layout is the default. The report retains raw samples and computed medians. All generated and moved files live in a temporary fixture.

All 30 Go packages, the affected tree/app/cleanup/duplicates race suites and the exact signed helper smoke passed. The helper smoke covers scan, guarded cleanup results and byte-exact restore.

## Idle sample

After a completed exact search on build 455, 21 samples over 20.4 seconds measured the instrumented Swift debug window and the actual release helper. The window used 0.06 CPU seconds with a median 94.4 MB RSS. The helper used 0.01 CPU seconds with a median 12.9 MB RSS. This is an idle footprint for a small scanned fixture after comparison. Release UI memory, repeated navigation growth, peak memory during work and whole-app lifetime require additional measurements.

## Atomic result save

The previous save assembled the complete gzip output in RAM before writing the state file. Build 456 streams the gzip output through a 256 KiB buffer into the temporary file. Sync, mode, close and atomic rename remain in the state writer. A simulated serialization error leaves the previous result available and removes the incomplete temporary file. The complete result still loads using the same format.

On a 540,001-node synthetic tree, five alternating local samples measured `App.saveLast` including gzip, filesystem writes, sync and metadata publication. Median Go heap allocation fell from 35.83 MB to 2.54 MB per save. Median wall time moved from 246.2 ms to 254.0 ms. An unbuffered streaming trial had substantially higher latency and was discarded. `go test ./internal/app -run '^$' -bench '^BenchmarkPersistScan$' -benchmem -benchtime=650ms -count=5` reproduces the stage benchmark.

All 30 Go packages and the state/app/cleanup race suites passed. The signed 456 helper passed bound scan, replacement refusal, incremental versus full age matching, and isolated app reset, removal and restore. Next measurements cover an actual changed-folder refresh and heavier isolated file I/O alongside native frame timing.
