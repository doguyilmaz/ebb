# Reuse macOS directory buffers within a scan

Build **0.8.497 /743** gives each active bulk directory read exclusive use of one native buffer set. It uses the same buffer to open the directory and read its attributes. Idle sets remain available to the current scan across Go garbage collections. The reader, and therefore its buffers, retires with the scan. Concurrent readers still share the platform's clone-attribute availability check.

## Profile and reader count

Builds 741 and 742 each scanned and saved 55,032 files and 55,279 directories in five paired passes on local APFS. Both produced the same tree fingerprint, exact duplicate groups, review targets and restored bytes. Median scan CPU was 3.91 s and 3.92 s. The setup runs the helper directly with generated data and a fresh sandbox. Metadata caches are warm.

On a separate 28,000-file folder-heavy fixture, the Go CPU profile attributed 74.4% of samples to the native directory-open path. Fresh reader buffers accounted for 29.3% of sampled allocated bytes. In eight paired trials at each setting, three readers took 550 versus 511 ms at four on the folder-heavy fixture and 614 versus 532 ms on the wide directory fixture. The default remains four on Apple Silicon. [Read the reader-count and resource samples](../../dist/native/Comparisons/742-743/measurements.json).

## Allocation benchmark

Both implementations used four native readers on the same fixture with 28,000 files in 28,141 directories. The benchmark alternated binaries over three runs per implementation, with seven scans per run.

| Median | 742 source | 743 source |
| --- | ---: | ---: |
| Go heap bytes allocated per scan | 28.76 MiB | 22.36 MiB |
| Allocations per scan | 114,965 | 114,287 |

Allocated bytes fell 22.3%. These are cumulative allocation measurements. Peak process memory is measured separately. The walk-only timings overlapped.

## Prepared bundle and results

Seven alternating pairs per layout each scanned 55,032 files and saved a tree with the bundled helper. The timed full scan includes saving and process startup.

| Layout | Peak physical footprint, 742 → 743 | Peak RSS, 742 → 743 | Full scan, 742 → 743 | CPU, 742 → 743 |
| --- | ---: | ---: | ---: | ---: |
| 55,279 directories | 30.09 → 25.55 MiB | 45.64 → 42.05 MiB | 1,099 → 1,025 ms | 3.64 → 3.74 s |
| 279 directories | 12.00 → 12.33 MiB | 27.36 → 27.59 MiB | 86.2 → 86.5 ms | 0.16 → 0.16 s |

The folder-heavy peak physical footprint fell in all seven pairs, with a 15.1% lower median. The paired differences in full-scan wall time ranged from 1,074 ms faster to 1,103 ms slower. CPU also varied, so this experiment supports a memory improvement for the folder-heavy workload. The file-heavy results were close and mixed.

Every pair produced the same saved tree fingerprint. The workload verified duplicate proofs and groups, reviewed extra-copy paths, surviving keepers, and SHA-256 after Undo. The bound-folder test used a separate 12,000-folder fixture and five pairs of edits. Each helper retained the selected identity, reread one directory, and published the same file allocation. Median walk time was 0.74 ms on both. Wall times varied with starting order.

Strict bundle signature verification, all 30 Go test packages, `go vet ./...`, the walk/app/server race suites and six packaged selected-location and duplicate checks passed. This run covers the bundled engine on local APFS with warm metadata caches. Cold caches, other disks and the desktop app's long-running memory remain separate scopes.
