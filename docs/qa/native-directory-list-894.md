# Browse file list on a wide folder

In build 894 the directory service fills one bounded set of rows. The accepted rows become the response. The service builds a heap only when the limit is reached and reuses the displayed path when attaching metadata to a saved row. It still reads every directory entry for the match, changed-entry and unreadable counts. An empty result finishes before looking up notes, mounts or cleanup rules.

## Allocation

A Go allocation profile on build 893 attributed 24.9% of sampled bytes to the growing candidate heap across the mixed-folder 5000-row and unmatched workloads. Native directory metadata reads accounted for the largest share of sampled CPU. The table gives median MiB allocated per directory request in four alternating pairs on an Apple M2 Pro with macOS 26.7.1. Each binary ran twelve requests per workload per pair with a fresh generated folder and warm filesystem metadata.

| Workload | 893 | 894 |
| --- | ---: | ---: |
| 5000 returned, 3500 saved folders and 7000 small files | 9.66 | 6.74 |
| 5000 returned, 12,000 saved folders and 1200 small files | 12.20 | 7.31 |
| 5000 returned, 12,000 small files | 9.03 | 7.54 |
| 120 returned, mixed folder | 2.52 | 2.45 |
| No matches, mixed folder | 1.93 | 1.86 |

The existing benchmark also exercised the 120-row limit, case-insensitive matches and misses in all three folder layouts. The paired observations include request duration, bytes allocated and allocation count for each case. [Go observations](../../dist/native/Comparisons/893-894/go-pairs.json).

## Bound-folder comparison using the release helpers

Both strictly verified local bundles scanned the same generated APFS folder through the selected-location API. Each helper returned six responses for each of six queries. All 72 responses matched the baseline for every field and row position. The checks verified result counts, size and path order, unchanged scan IDs, and the original file contents and identity metadata after the reads.

| Request | 893 CPU ms | 894 CPU ms | 893 round trip ms | 894 round trip ms | 893 physical MiB | 894 physical MiB |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| complete | 36.99 | 30.48 | 34.99 | 30.87 | 18.58 | 15.81 |
| top | 17.10 | 19.04 | 16.58 | 17.58 | 16.92 | 14.95 |
| case | 22.99 | 21.69 | 21.01 | 20.47 | 16.47 | 14.95 |
| unicode | 22.53 | 22.81 | 21.76 | 22.53 | 16.59 | 14.95 |
| absent | 18.01 | 16.21 | 16.85 | 15.86 | 15.64 | 14.95 |
| stored | 27.67 | 24.02 | 24.79 | 22.54 | 16.74 | 15.95 |

Each value is a median across five measured requests after a warmup, with the two helpers alternating order. Round trip includes local HTTP and client JSON parsing. Physical footprint was sampled immediately after each request. Per-request allocated bytes count transient heap traffic across the call. These measurements cover the local helper and leave display timing, sustained desktop memory and remote providers open. [Release samples and helper fingerprints](../../dist/native/Comparisons/893-894/release.json).

All 30 Go packages with tests passed. The directory, saved children, finding provenance and path-boundary tests passed three times under the race detector. The fixtures also cover placeholders, hard links, notes, user protection rules and display-path ordering across firmlinks.
