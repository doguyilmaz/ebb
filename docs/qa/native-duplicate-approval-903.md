# Duplicate review after a file changes

Build 0.8.657 (903) verifies the selected keeper and every proposed Trash target when the user approves a review. A file can change while the review is open, including an edit that preserves its size and modification time. The engine compares the file identity and metadata captured during content matching. It reads file metadata at approval. Each Trash action also checks its keeper and target immediately before the move.

A rejected review leaves the pending queue and clears any earlier approval. The Mac review offers **Back to Duplicates**. A saved-scan review carries its search timestamp, so rejection marks only the matching search as needing a refresh. Independent folder searches use their own search identity. A third copy left unchecked is outside the approved pair.

## Folder review cost

The benchmark creates 65 identical 1 MiB files in one folder, selects one keeper and measures revalidation of the 64 targets after matching. On an Apple M2 Pro, five runs of 20 iterations gave the following medians. Allocation figures count cumulative Go allocations per revalidation.

| Folder review revalidation | Elapsed | Bytes allocated | Allocations |
| --- | ---: | ---: | ---: |
| Earlier per-target directory traversal | 24.04 ms | 2,167,308 | 16,192 |
| Batched directory verification | 0.56 ms | 66,096 | 462 |

The batch checks the root and each selected parent on both sides of the file reads. Selected files still receive individual checks, and each group reuses its keeper check. Run the benchmark with `go test ./internal/dupes -run '^$' -bench '^BenchmarkFolderReviewRevalidation$' -benchtime=20x -count=5` on macOS.

## Packaged comparison

Each signed helper searched a temporary Documents folder containing 65 equal 1 MiB files. It created, approved and discarded the same review with 64 targets. The test checked the exact keeper and target paths and verified the contents of all 65 files afterwards. For each build, six fresh processes each performed one warm-up and five timed reviews. Build order alternated between pairs. The table reports the median of the six process medians. CPU and physical footprint come from macOS process counters.

| Per review | 902 | 903 |
| --- | ---: | ---: |
| Prepare, elapsed | 24.69 ms | 8.96 ms |
| Prepare, helper CPU | 26.58 ms | 10.03 ms |
| Approve, elapsed | 0.74 ms | 1.12 ms |
| Approve, helper CPU | 0.41 ms | 0.79 ms |
| Helper footprint after preparation | 8.88 MiB | 9.97 MiB |

In a separate two-file test, both signed helpers approved the original selection. After an edit to the keeper, 902 accepted a second approval in both the saved disk search and the independent folder search. Build 903 rejected both approvals, returned an empty review queue and refused execution. Both files matched their expected contents and the operation history stayed empty. Go integration tests also cover a fresh search and Undo restoring the files byte for byte.

## Mac review

The detail sheet for a verified pair now labels the full path of the file that stays and the path of the file proposed for Trash. Each row copies its own path. Blocked items, unprocessed items and result details use the existing outcome presentation. The 820-point review was rendered in both appearances. At 520 points, two long locations sharing the same prefix wrapped, with the complete filenames visible in separate rows. [Compare the detail layouts](../../dist/native/Comparisons/902-903/compare.html).

The Go suite and the race-enabled app, server, clean and dupes suites passed. The final native run passed 56 XCTest cases and 23 Swift Testing cases, including legacy review decoding and rejection of a stale approval while a newer search is displayed. The Mac display was asleep. Physical input frame pacing and long-session memory growth remain open.
