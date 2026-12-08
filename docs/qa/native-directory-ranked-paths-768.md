# Reduce allocations in wide Browse folders

Build **0.8.522 /768** rejects a live small-file candidate before building its full path when allocation ties and both paths share the directory prefix. Within that prefix, the name has the same order as the full displayed path. A stored path mapped outside the prefix by a macOS firmlink still uses the full-path comparison.

The request still visits every entry to compute the totals and search counts. Selected rows keep the same metadata, protection, notes and order. The directory and volume checks still run through the existing reader.

## Measurements

The `BenchmarkWideDirectory` Go fixture used six serial, alternating pairs of the 767 and 768 source builds with eighteen iterations per workload. An Apple M2 Pro running macOS 26.7.1 was on AC power. Each benchmark seeded its own local directory and scanned it before timing requests. The OS cache was warm. Allocation figures report bytes allocated per request during the benchmark. Process footprint is a separate measurement.

| Folder and request | 767 allocated per request | 768 allocated per request | 767 median wall time | 768 median wall time |
| --- | ---: | ---: | ---: | ---: |
| 12,000 small files, first 120 | 3.78 MiB | 1.71 MiB | 29.9 ms | 23.7 ms |
| 3,500 folders and 7,000 small files, first 120 | 4.42 MiB | 3.25 MiB | 21.8 ms | 18.9 ms |
| 12,000 folders and 1,200 small files, first 120 | 7.30 MiB | 7.15 MiB | 30.3 ms | 28.9 ms |
| 12,000 small files, 5,000 rows | 10.52 MiB | 10.03 MiB | 44.3 ms | 43.5 ms |
| 12,000 small files, unmatched query | 1.76 MiB | 1.76 MiB | 24.1 ms | 27.4 ms |

For the 120-row small-file workload, allocation fell by 54.8% and the number of heap allocations fell from about 24,528 to 13,213. The baseline allocation profile attributed 56.1% of sampled bytes to the live path-construction line. Native directory reads dominated the CPU profile. Wall times overlap, including the unmatched control and the first 120 rows. Physical footprint and display timing remain separate checks.

## Verification

- All 30 tested Go packages passed. Six directory and Browse cases passed with the race detector. Cases cover the display-path order across firmlinks and live files in the same folder, filtering and limits, saved evidence, and unavailable folders.
- The two strictly verified app bundles supplied the helpers for an exact HTTP comparison. Both scanned the same 15,502-file fixture, once using the usual scan and once using a location bound to its recorded identity. Each mode compared all fields and the row order in eighteen directory responses across three folder layouts, Unicode and case-insensitive queries, empty results and limits from 1 to 5,000. All 36 responses matched. The fixtures retained their contents and identities, the helpers recorded zero file operations and the owned processes exited.

[Allocation chart](../../dist/native/Comparisons/767-768/benchmark.html) · [Paired observations and packaged verification](../../dist/native/Comparisons/767-768/verification.json).
