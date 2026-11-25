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

### Release idle after opening a saved scan

Build 457 used the release executable and the exact packaged helper in an isolated bundle with its own identifier, sample home and port. The main executable matched the prepared binary after removing the code signatures for comparison. The test launched three fresh processes through LaunchServices. Each opened a completed scan of 612 generated files on local APFS. Sampling began three seconds after the isolated helper served the saved status. `ps` sampled process RSS and cumulative CPU once per second for 21 samples, separately for the Swift process and the Go helper. The machine was an arm64 Mac14,9 with 32 GiB of RAM and macOS 26.7.1. LaunchServices opened the app in the background. No UI testing library was injected.

| Run | UI median RSS | UI CPU in ~20 s | Helper median RSS | Helper CPU in ~20 s |
| --- | ---: | ---: | ---: | ---: |
| 1 | 111.8 MiB | 0.05 s | 22.3 MiB | 0.00 s |
| 2 | 111.8 MiB | 0.06 s | 22.6 MiB | 0.00 s |
| 3 | 112.0 MiB | 0.06 s | 22.1 MiB | 0.00 s |

The UI peaked at 116.8 MiB among these samples. `ps` reports CPU to 0.01 s and includes shared resident pages in RSS. These values establish a short idle baseline on a small saved scan. The different build, data and harness prevent a direct comparison with the 455 debug sample. All 612 fixture files matched their SHA-256 baselines after the runs.

### Release idle after repeat navigation

A fourth process opened the same saved scan. An external macOS Accessibility client pressed Browse, Clean up, Apps, Duplicates and Storage, in that order, ten times. It checked unique content after every press. The app and helper retained the same PIDs throughout. The pre-navigation reading used an already settled process. Each later reading began three seconds after returning to Storage, with sampling identical to the idle baseline. AX observation and input take place before the measured idle interval.

| Storage after | UI median RSS | UI CPU in ~20 s | Helper median RSS | Helper CPU in ~20 s |
| --- | ---: | ---: | ---: | ---: |
| No navigation | 91.3 MiB | 0.01 s | 18.6 MiB | 0.00 s |
| One loop | 127.4 MiB | 0.03 s | 19.2 MiB | 0.01 s |
| Five loops | 128.2 MiB | 0.04 s | 19.2 MiB | 0.00 s |
| Ten loops | 98.4 MiB | 0.06 s | 14.4 MiB | 0.01 s |

Fifty navigation and content checks passed. UI RSS increased between the first two intervals and fell from 126.0 MiB to 98.3 MiB during the final interval. Helper RSS also fell during the final interval. This is a single repeated-navigation run over a small scan. The counters include system-managed resident pages and are insufficient to attribute the changes to specific allocations. Large inventories, longer runs, foreground frame pacing and leak diagnosis remain open. All 612 files matched their baseline hashes again.

## Atomic result save

The previous save assembled the complete gzip output in RAM before writing the state file. Build 456 streams the gzip output through a 256 KiB buffer into the temporary file. Sync, mode, close and atomic rename remain in the state writer. A simulated serialization error leaves the previous result available and removes the incomplete temporary file. The complete result still loads using the same format.

On a 540,001-node synthetic tree, five alternating local samples measured `App.saveLast` including gzip, filesystem writes, sync and metadata publication. Median Go heap allocation fell from 35.83 MB to 2.54 MB per save. Median wall time moved from 246.2 ms to 254.0 ms. An unbuffered streaming trial had substantially higher latency and was discarded. `go test ./internal/app -run '^$' -bench '^BenchmarkPersistScan$' -benchmem -benchtime=650ms -count=5` reproduces the stage benchmark.

All 30 Go packages and the state/app/cleanup race suites passed. The signed 456 helper passed bound scan, replacement refusal, incremental versus full age matching, and isolated app reset, removal and restore. Next measurements cover an actual changed-folder refresh and heavier isolated file I/O alongside native frame timing.

## Selected folder refresh

The signed 458 and 459 helpers each scanned a generated APFS tree containing 24,000 project folders under 100 parent folders. Each paired repetition rewrote one nonempty file in one project folder. Both helpers started a refresh through `/storage/scans` after their watchers reported the change. There was one warm-up per helper and five measured pairs, alternating order. The wall measurement ends after the new result is saved and visible through `/status`.

| Stage | 458 full walk | 459 bound change check |
| --- | ---: | ---: |
| Median wall time | 741.87 ms | 44.47 ms |
| Wall time range | 709.67–769.48 ms | 31.26–131.86 ms |
| Median file walk | 706.14 ms | 0.29 ms |
| Project folders read again | 24,000 | 1 |

All paired results reported the same selected identity, folder count, file count and allocated size. The saved changed file’s path, size and timestamps matched, and the original generated content stayed intact. The independent Go regression compared every reachable node against a full scan. Setup and macOS event delivery before the request are outside the timing. The benchmark uses warm local metadata with one changed folder. Large changes, event loss, physical removable storage and provider-backed locations have different costs. The attached APFS image and offline tests verify fallback behavior separately.

Reproduce with `python3 scripts/native-bound-refresh-benchmark.py BEFORE_HELPER AFTER_HELPER /tmp/ebb-bound-refresh.json`. The script creates only its own fixtures. The report contains each sample and the medians.
