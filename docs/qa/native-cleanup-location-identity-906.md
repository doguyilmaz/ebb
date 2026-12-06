# Identifying recorded Cleanup locations

Native 0.8.660 (906), compared with 0.8.659 (905).

The 430 pt inspector fixture contains two 10 MB files named `frames.bin`. Both sit beneath `Deliverables/Render Cache`, one in North Pier and the other in South Pier. South Pier is protected. The baseline rendered the same text twice. The new preview shows the two branch names below the filename and labels the protected row **Kept**. The full path remains available on hover. VoiceOver names the exact path on each Finder button in the preview and the table. The preview reads at most two recorded targets. It performs no filesystem lookups.

In Locations, **Name** previously ordered absolute paths by the first differing folder. The table now displays and sorts the filename using natural ordering and breaks filename ties by the full path. Search still includes the parent directories. The test covers numeric suffixes, names shared between folders, a leading combining mark, a trailing slash, root, and a relative command containing slashes.

The selected native suites passed 60 XCTest and 61 Swift Testing cases, including review scope, a retired inspector, changed protection rules, selection and table interaction. Mounted light and dark renders cover the narrow preview and full inspector. This run exercised synthetic findings. It did not execute a real trash operation or measure foreground frame pacing. The packaged app passed strict deep signature verification.

A 524 × 320 pt AppKit window also mounted the production Locations table with 24,000 rows. Scrolling to rows 0, 8,001, 16,000, 23,999 and back to 1 kept at most seven AppKit row views available. Every destination showed the correct file path and folder-rule state. The window test used synthetic data and programmatic scrolling.

## Location index measurements

An optimized standalone process called the production index with 24,000 shuffled targets, 400 different filenames and 60 distinct parents per filename. Each pass verified all 24,000 output positions, the exact path filter and restoration of the complete order. After one warmup, the five-run medians were 130.09 ms for a newly created index sorted by name, 32.25 ms for path search on the cached order and 1.43 ms to clear the query. Resource readings for the entire six-pass process were 0.99 s user CPU, 18.31 MiB maximum RSS and 12.58 MiB peak memory footprint. These numbers describe the index workload. They do not measure scrolling, the whole app or a speedup over 905.

[Local before and after](../../dist/native/Comparisons/905-906/compare.html) · [Dark preview](../../dist/native/Comparisons/905-906/after-dark.png) · [Full inspector](../../dist/native/Comparisons/905-906/inspector-dark.png) · [Timing samples](../../dist/native/Comparisons/905-906/index-times.json)
