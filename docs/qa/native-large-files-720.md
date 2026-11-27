# Large files on a recorded scan

Build **0.8.474 /720** stops work when a Large files request is canceled. It can stop waiting for the saved scan while a second request continues using the same read. The ranking checks cancellation within a directory and skips branches whose recorded allocation cannot meet the requested threshold or improve the result. The existing size order, selection at ties, file age cutoff and path scope are preserved.

## Tree benchmark

Seven alternating pairs followed one warmup per executable on an Apple M2 Pro with 32 GiB RAM, macOS 26.7.1 (25G241), Go 1.26.11 and AC power. macOS reported no thermal or performance warning. The in-memory benchmark requests the largest 200 eligible files by size and age.

| Generated tree | Time per call, median 719 → 720 | Recorded range 719 → 720 | Go bytes allocated per call |
| --- | ---: | ---: | ---: |
| Mostly folded, 20,000 branches with up to six child folders | 306 → 49 µs | 295–740 → 47–56 µs | 373,664 → 3,616 |
| Dense, 120,000 stored files in 20,000 directories | 634 → 460 µs | 592–1,165 → 440–551 µs | 375,128 → 375,128 |
| Wide, 120,000 stored entries in one directory | 451 → 245 µs | 429–744 → 226–336 µs | 4,568 → 4,568 |

## Packaged helper comparison

Each build scanned the same generated APFS source with 56,260 files and 56,403 directories. The source included 56,000 small folded files in 400 batches and 260 recorded media files. Two media files exceed the desktop's default 100 MiB threshold. Each series has seven alternating pairs and one warmup. Each sample contains 15 synchronous requests. The first series groups each workload. The second rotates workloads and alternates the starting build. The third uses fresh helper processes that reopen the saved scan and rotates workloads again. All three use a warm OS cache.

| Workload | Live after scan HTTP ms 719 → 720 | Live after scan helper CPU ms 719 → 720 | Reopened helper CPU ms 719 → 720 |
| --- | ---: | ---: | ---: |
| Root, desktop default 100 MiB minimum | 0.442 → 0.289 | 0.340 → 0.154 | 0.340 → 0.168 |
| Root, 1 MiB minimum with 260 matching files | 0.992 → 0.833 | 0.702 → 0.523 | 0.796 → 0.581 |
| Root, 50 files older than one year | 0.572 → 0.408 | 0.432 → 0.252 | 0.456 → 0.236 |
| Projects, all files below the minimum | 0.446 → 0.281 | 0.328 → 0.148 | 0.335 → 0.171 |
| Media, 260 matching files in one folder | 0.857 → 0.837 | 0.538 → 0.538 | 0.618 → 0.525 |

The live columns use the rotated series. For the default request, reopened HTTP time fell from 0.489 to 0.290 ms. It fell in every reopened pair, with differences from −0.223 to −0.135 ms. In the first grouped series, the Media control was slower on 720, with medians of 0.854 and 1.093 ms. The subsequent rotated series differed by −0.054 to +0.045 ms across pairs, and the reopened series by −0.198 to +0.046 ms.

At the end of the rotated root-query batches, median helper RSS was 48.84 → 51.25 MiB and physical footprint was 25.30 → 26.36 MiB. Lifetime peak footprint, which includes the preceding full scan, was 29.97 → 34.00 MiB. The reopened root-query batches observed 31.98 → 31.84 MiB RSS, 17.67 → 17.49 MiB footprint and 17.70 → 17.49 MiB lifetime peak. Every request batch recorded zero attributed disk writes. The raw counters preserve attributed reads and wakeups, as well as the full wall-time observations. [Raw paired data](native-large-files-720.json).

## Correctness and repeatability

The paired HTTP probes compared complete ordered responses, including the file paths, sizes and evidence. The original scan metadata, both snapshot files and the content hashes, modification times and identities of the 260 media files were unchanged. The controlled Go tests verify ranked ties, folder scope, cancellation within a wide directory without partial results and cancellation while another caller waits for a saved scan. The 30 Go packages, four race-tested packages, strict signatures and six signed selected-location and duplicate controls passed.

Open 719 and 720 through the [local comparison catalog](native-comparison-catalog.md) and select **Browse → Large files** on the same saved scan. Use `scripts/native-large-files-benchmark.py` with the two `Contents/Helpers/ebb` paths and a fresh output path for automated comparison. Add `--reopen --first after` to repeat the reopened series. The generated fixture needs about 1 GiB of temporary disk space. Desktop frame timing, end-to-end input cancellation and other filesystems remain open.
