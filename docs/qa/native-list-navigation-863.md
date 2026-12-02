# Returning to large native lists

Build 0.8.617 (863) keeps the display order of one Browse listing as indices into the original file array. A new large live listing, an unfiltered saved listing and the Name column action can prepare Finder's natural filename order off the main actor. A replacement request or a closed table retires its pending sort. Equivalent responses reuse their cells. A change to the exact UTF-8 filename, path or protection flags updates the row and its cleanup controls.

In Duplicates, a choice edit checks the rows AppKit has materialized, including prefetched rows. Rows reached later read the current choices. The comparison pane can use the existing index for the displayed result to find its selection. In Apps, the icon grid sizes both columns from the viewport. A running-status change updates the indicator and accessibility label for the affected app. Captions, selection and the reading position continue to follow the installation path.

## Foreground Browse journey

Build 862 and an earlier signed 863 candidate opened the same saved scan of 2,000 local files. In three fresh app sessions per build, the probe opened Browse → List, confirmed the largest file, clicked Name, verified the first naturally sorted filename and made four Storage → Browse round trips. It polled the first native accessibility row. The order of the builds alternated across pairs. The probe verified all source-file hashes and modification times and waited for each desktop and owned helper to exit. A later fix retained existing cells when a fresh response carries byte-identical paths and equal file data. The Mac locked before the foreground replay could be repeated on that final executable. The mounted AppKit tests, list timings and signed-process startup measurements below use the final revision. [Per-session measurements and executable identities](../../dist/native/Comparisons/862-863/browse.json).

| Time until the first correct filename was accessible | 862 | Earlier 863 candidate |
| --- | ---: | ---: |
| Name click, median of three sessions | 96.9 ms | 80.6 ms |
| Return from Storage, median of twelve visits | 129.2 ms | 121.6 ms |

These observations include accessibility polling, scheduling and page layout. In a separate ScreenCaptureKit run on the earlier signed candidate, the first visible map change occurred 158 and 125 ms after the two Browse actions. Both returns to Storage changed after 90 and 80 ms. The probe verified the destination and the same unobscured window bounds across all four actions. [Window capture and per-frame observations](../../dist/native/Comparisons/862-863/frames.json) · [File-list probe](../../dist/native/Comparisons/862-863/LiveList.swift).

## Virtualized AppKit workloads

Five measured process pairs alternated order after one warm-up per build. Both probes used the optimized SwiftPM production modules and the same mounted AppKit fixtures. The Browse return value is the median of the per-process medians across seven new table coordinators. Each process also changed the cloud-protection flag on an existing path, checked the natural ordering and inspected the corresponding controls. [Samples, CPU time and peak RSS](../../dist/native/Comparisons/862-863/lists.json).

| Workload | 862 median | 863 median |
| --- | ---: | ---: |
| First mount of 5,000 shuffled filenames without a prepared order | 71.6 ms | 61.8 ms |
| Reopen the same name-sorted table | 48.1 ms | 21.2 ms |
| Mount after a protection change | 48.1 ms | 43.7 ms |
| 24 choice changes across 16,384 duplicate groups, six realized rows | 97.8 ms | 3.2 ms |
| 200 status updates in a 1,000-app grid, six realized tiles | 22.2 ms | 6.4 ms |
| User CPU seconds for the combined fixture process | 0.68 s | 0.35 s |
| Peak resident memory for that process | 83.1 MiB | 81.3 MiB |

Both builds virtualized the lists. Across 240 successive 24-point scrolls in an 850 × 440 window, the 5,000-row table materialized at most eight row views on either build. The final jump reached the exact filename at index 4,999. The median per-process 95th percentile for a scroll step including AppKit layout was 1.08 ms on 862 and 1.02 ms on 863. The clock stopped after layout and excluded compositor presentation. [Scroll samples](../../dist/native/Comparisons/862-863/scroll.json) · [Scroll probe](../../dist/native/Comparisons/862-863/Scroll.swift).

The release fixtures also check the state of an offscreen row when it appears and preserve the selected app across window resizing. Set `EBB_BENCH_NATIVE_LISTS=1` for the repeated Browse samples in the release XCTest. [Browse and Duplicates fixtures](../../macos/Tests/EbbDesktopTests/LargeListInteractionTests.swift) · [Apps fixtures](../../macos/Tests/EbbDesktopTests/InstalledAppsGridTests.swift).

## Repeated navigation and file operations

The earlier signed 863 candidate and build 862 completed eight Storage → Duplicates → comparison → Storage trips after warm-up. The candidate's desktop physical footprint was 75.6 MiB after the first trip, 81.1 MiB after the eighth and 77.3 MiB after four seconds idle. The corresponding 862 samples were 71.4, 77.8 and 74.1 MiB. The candidate helper stayed around 8.5 MiB. Desktop CPU time during the route was 4.22 seconds on the candidate and 4.19 seconds on 862. One earlier probe timed out waiting for the comparison preview accessibility label. The paired rerun reached every required preview on each build. [Process counters by cycle](../../dist/native/Comparisons/862-863/navigation.json).

The final packaged app also opened a saved 28-file scan in two measured launches per build after a warm-up. During four settled seconds, median desktop physical footprint was 41.9 MiB on 863 and 41.3 MiB on 862. The helpers used 8.3 and 8.2 MiB respectively. Each desktop used about 0.15 ms of CPU over those four seconds, with zero attributed disk reads or writes. This run measured the processes behind the locked screen. [Startup phases and idle samples](../../dist/native/Comparisons/862-863/startup.json).

In three rotated trials per executable, Apple's `leaks` reported 18,592–18,704 bytes on the final list fixture, 18,432–18,704 bytes on the old fixture and 18,816 bytes on an independent AppKit window hosting a SwiftUI label. A separate final-build run reported 25,088 bytes. Every reported root stack led to App Intents and LinkServices creating XPC connections. Long-session growth and physical display pacing remain open. [Allocation counts and root stacks](../../dist/native/Comparisons/862-863/leaks.json).

Both packaged helpers also scanned 55,032 generated files and found the same 16 exact-copy groups. The probe checked each copy's identity before the operation, then verified both copies' original paths and SHA-256 digests after Trash and Undo. Each pair produced matching saved-tree fingerprints. Each full scan started a fresh helper process with warm filesystem caches.

| Layout and measured pairs | 862 full scan | 863 full scan | 862 / 863 scan CPU |
| --- | ---: | ---: | ---: |
| 279 directories, three pairs starting with 862 | 78.0 ms | 84.1 ms | 0.15 / 0.16 s |
| 279 directories, five new pairs starting with 863 | 78.6 ms | 76.5 ms | 0.15 / 0.15 s |
| 5,779 directories, three pairs | 164.7 ms | 164.3 ms | 0.54 / 0.54 s |

The direction of the ordinary scan difference reversed on the independent repeat. The deep scan had similar medians. Per-stage measurements include refresh, exact-copy search, review, Trash, both restore paths, CPU and physical footprint. [File operation samples and integrity checks](../../dist/native/Comparisons/862-863/file-operations.json).

The full release suite passed 1,276 XCTest cases and 384 Swift Testing cases. All seven fixture-dependent XCTest cases passed in separate runs using the final test executable. The helper suite passed in 30 Go packages. The native integration checks used a generated home and covered scanning, package and file listings, duplicate keeper validation, protected review targets, Trash, exact-byte undo and helper shutdown. Separate native flows covered a chosen folder, removed-app leftovers, and photo and PDF comparisons. [Verification](../../dist/native/Comparisons/862-863/verification.json).

The launch and allocation benchmarks now remove the temporary bundle's URL cache, HTTP storage and preferences after its process exits. A fresh signed launch verified all three paths disappeared. Cleanup of 309 retired test identities recovered 126.6 MiB from those locations. The tool tests cover live processes, invalid identifiers and symbolic links. [Cleanup tests](../../scripts/tests/test_native_benchmark_cleanup.py).
