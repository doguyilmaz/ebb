# Wide-directory scan memory on macOS

Native 0.8.661 (907) compared with 0.8.660 (906) on local APFS and Apple M2 Pro. A Go allocation profile for one folder of 48,000 small files attributed 92.9% of sampled allocated bytes to appending entry records and name bytes inside the bulk reader. Both arrays grew by copying previously read entries.

The reader now reserves space for each native read. Ordinary folders still fit in a reusable batch. Once a folder outgrows the existing 16,384-entry pool limit, subsequent reads can start a new block. The tree builder visits the blocks in kernel order. Each entry uses offsets into the name bytes from its own block. A wide batch leaves the pool when the builder finishes. The inspection budget is charged before accepting each kernel read.

## Full scans using the signed apps’ helpers

Each process started with an empty disposable state directory and ran `ebb scan <fixture> --full --json`. The fixture held 48,000 empty files, 12 retained files at or above 1 MiB, and three subfolders with contents. The order alternated between builds. Results below are medians of seven pairs after one warmup pair. Timings include warm filesystem caches.

| Whole helper process | 906 | 907 |
| --- | ---: | ---: |
| Peak physical memory footprint | 25.16 MiB | 14.61 MiB |
| Maximum RSS | 40.77 MiB | 30.11 MiB |
| User + system CPU | 0.08 s | 0.08 s |
| Elapsed, including startup and save | 103.44 ms | 101.03 ms |

The observed wall-time ranges overlap (99.69–104.38 ms and 96.81–103.82 ms). The footprint ranges were 23.05–26.72 MiB and 14.02–14.95 MiB. All 16 runs enumerated 48,015 files and five directories with zero read problems. The saved trees had the same normalized SHA-256 across every run. The fingerprint covers every node and its absolute path, omitting only scan-local arena indices.

## Scanner workload controls

Separate Go benchmark processes ran four scans per sample, seven alternating pairs after one warmup pair. Fresh reader per iteration, default concurrency, `BenchmarkScanHome/bulk` and `-benchmem`. Go allocation totals count temporary memory throughout one scan. Process peak footprint is the high-water mark across the four scans.

| Generated layout | Allocated bytes / scan, 906 → 907 | Median time / scan | Median process peak footprint |
| --- | ---: | ---: | ---: |
| 1 × 48,000 files | 28,139,698 → 10,797,248 | 58.92 → 58.19 ms | 27.00 → 18.09 MiB |
| 32 × 2,800 files | 11,067,580 → 8,887,564 | 40.07 → 40.27 ms | 18.14 → 19.08 MiB |
| 300 × 8 files | 4,780,780 → 4,706,468 | 4.27 → 4.25 ms | 13.83 → 14.72 MiB |

An initial implementation split medium directories as well. This increased allocation in the 32-folder control from 11.48 to 14.07 MB/scan. The shipped implementation keeps those folders eligible for pooling. The lower peak footprint applies to the wide workload. No UI frame pacing, cold-cache or remote-volume timing was measured here.

## Correctness and scope

A native targeted inspection retained all 19,884 long UTF-8 names across multiple blocks and verified each file’s logical size. A limit of 19,883 rejected the inspection without publishing a partial result. The regular Go suite passed across 30 tested packages. The race-enabled scanner, tree, app and server suites passed, including stop and descriptor cleanup coverage. The strict local signature check and all seven packaged bound-scan checks passed, including rescan, review discard, selected-root replacement refusal, exact duplicates and recovery.

[Watch the footprint comparison](../../dist/native/Comparisons/906-907/scan.html) · [Packaged samples](../../dist/native/Comparisons/906-907/packaged.json) · [Scanner samples](../../dist/native/Comparisons/906-907/walk.json) · [Exploratory medium-directory control](../../dist/native/Comparisons/906-907/exploratory-medium.json)
