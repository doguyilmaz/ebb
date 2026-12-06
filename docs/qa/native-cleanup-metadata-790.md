# Reduce temporary allocations during whole-folder review

Build **0.8.543 /789** converts every entry returned by the native directory batch into a Go string during whole-folder validation. Build **0.8.544 /790** validates the name bytes inside the batch and creates path strings when it needs to visit a directory or report a protected entry. Browse continues to receive owned filename strings.

Preparation, approval and execution still recheck the folder independently. Entry errors, malformed names, online-only items, synced descendants, mount boundaries and changed identities continue to stop the check. The new name regression includes an online-only regular file with a Unicode name and verifies the exact location reported.

## Metadata benchmark

Five warm metadata samples per version on Apple M2 Pro. Each pass traversed 20,000 generated files.

| Layout | 789 median wall time | 790 median wall time | 789 allocated per pass | 790 allocated per pass |
| --- | ---: | ---: | ---: | ---: |
| 20 child folders, 1,000 files each | 17.94 ms | 15.87 ms | 1,764,809 B | 1,124,802 B |
| 2,000 child folders, 10 files each | 56.70 ms | 55.21 ms | 2,633,672 B | 1,993,684 B |

Allocation counts fell by 20,000 per pass in both layouts. The folder-heavy wall-time ranges overlap. These counts measure bytes allocated by the benchmark, while the packaged measurements record process counters.

## Packaged helper measurements

One warm-up pair and five measured pairs used the same 20,000-file folder on APFS, with alternating run order and fresh helper processes. Every run checked the exact reviewed path, moved only that folder to the fixture Trash, and restored the original directory inode and the complete contents fingerprint. The neighboring file stayed byte-exact.

| Stage | 789 median request time | 790 median request time | 789 median helper CPU | 790 median helper CPU |
| --- | ---: | ---: | ---: | ---: |
| Prepare | 30.41 ms | 27.88 ms | 33.21 ms | 30.88 ms |
| Approve | 26.08 ms | 19.25 ms | 30.59 ms | 20.18 ms |
| Trash | 32.80 ms | 26.26 ms | 29.27 ms | 24.56 ms |
| Undo | 32.13 ms | 29.73 ms | 85.82 ms | 85.71 ms |

The request-time ranges overlap in every stage. At the Trash response, median helper RSS was 32.95 MiB and 32.41 MiB respectively. The median lifetime peak physical footprint through Undo was 17.19 MiB and 17.30 MiB. This is a small warm-cache comparison, with no demonstrated reduction in the peak footprint of the full process. Cold storage, cloud providers and UI frame pacing were outside the run.

## Verification

All 30 Go packages passed. Focused race tests exercised the native directory reader, the review and the HTTP routes. `go vet ./...` passed. Both packages passed strict deep local signature verification. The current helper passed seven additional checks covering scan selection, mixed review, duplicates and source replacement.

[Measurements](../../dist/native/Comparisons/789-790/review.html) · [Raw samples](../../dist/native/Comparisons/789-790/observations.json) · [Finder pair](<../../dist/Compare Apps/05 Önce ve sonra/789-790>)
