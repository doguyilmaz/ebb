# Entering Clean up from a saved Storage scan

Build 0.8.624 (870) reuses the cleanup findings received by Storage when the response identifies the current scan. It avoids a second request and the intermediate loading state on entry to Clean up. A different or missing scan ID, a refresh or invalidation, and a request to include ignored items still require a read. If Storage fails to refresh its findings, the previous list stays visible and live review waits for a successful read. The request-count regression failed on 869. [Entry and refresh tests](../../macos/Tests/EbbDesktopTests/OverviewFirstEntryTests.swift)

The AppKit outline now creates child row objects when AppKit requests children for a category. A collapsed category can select its eligible findings using the recorded IDs. An expanded category retains stable row objects, selection and scrolling.

## Packaged navigation

The two locally signed candidates each completed a warm-up and five measured launches, alternating the order, on the same saved fixture with 128 generated apps. Each launch made two Clean up → Apps → Storage circuits. All 60 measured transitions reached the expected destination with unchanged outer bounds and an unobscured foreground window. The helper exited each time. The source and scan fingerprints matched after the run. [Frame and resource samples](../../dist/native/Comparisons/869-870/navigation.json.gz)

| Median | 869 | 870 |
| --- | ---: | ---: |
| First Clean up entry, first changed frame | 132.5 ms | 122.6 ms |
| First Clean up entry, last sampled material change | 165.6 ms | 122.6 ms |
| Return to Clean up, last sampled material change | 82.7 ms | 83.8 ms |
| Desktop CPU during two circuits | 1.86 s | 1.82 s |
| Helper CPU during two circuits | 0.39 s | 0.39 s |
| Desktop lifetime peak physical footprint | 63.7 MiB | 64.3 MiB |
| Helper lifetime peak physical footprint | 12.6 MiB | 12.3 MiB |

The capture samples workspace pixels and counts a material change when a sampled RGB channel changes by more than 24. Each of the five first entries in 869 had two material changes. Each first entry in 870 had one. The times describe the displayed workspace. The request-count and cleanup selection tests separately check when the draft may be used.

## Closed and expanded categories

Five fresh debug-test processes per version timed the native outline update with one collapsed category and 10,000 findings, following group preparation. The median fell from 28.73 ms to 14.99 ms. The mounted category count stayed at one. Choosing the group kept the unrelated selection, added 9,000 eligible IDs and skipped all 1,000 ignored items before expanding. Expansion exposed all 10,000 child rows and allowed the last finding to be unchecked. A separate expanded-list refresh mounted nine name cells and preserved its viewport and selected finding. [Before](../../dist/native/Comparisons/869-870/outline-before.txt) · [After](../../dist/native/Comparisons/869-870/outline-after.txt) · [Outline tests](../../macos/Tests/EbbDesktopTests/CleanupOutlineTests.swift)

The focused run passed 68 XCTest cases and 54 Swift Testing cases, including leaving during an outstanding refresh, stale drafts, scan notifications, protected rows, outline teardown and the mounted workspace. [Earlier failures](../../dist/native/Comparisons/869-870/reproduction.txt) · [Final tests](../../dist/native/Comparisons/869-870/tests.txt)
