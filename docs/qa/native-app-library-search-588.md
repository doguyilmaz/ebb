# App library search and source changes

Build **0.8.342 / 588** keeps the app list in its established order while filtering by name or bundle identifier. Clearing the query reuses the complete listing. A query that already includes every entry keeps the same native list snapshot and viewport. Catalogue updates that only change coverage or observation metadata update the library status without sorting the rows again.

| Before | After | Why |
| --- | --- | --- |
| Typing ran the localized sort again for each result. | The active source is ordered when its apps or sort mode change. Searches filter those rows in their existing order. | Avoid repeated comparisons while typing and reuse the list when all rows still match. |
| Switching to Disk scan could fall back to another app before the scanned inventory arrived. | The inventory is loaded before switching sources. The open app is resolved by its exact path, including when the filter hides its row. | Keep the work on the chosen app when the new source contains it. |
| Choosing an unavailable app could restart the previous app's file check. | The original selection remains visible and the failed choice reports its error. | Keep inspection work tied to the requested application. |

Disk-scan removal choices are retained for each exact scanned path while visiting the live source. The scanned inventory prunes a draft if its path leaves that inventory. The first visible match becomes selected when a source started with no selected app. A previously selected app stays open while it exists in the active source.

## Measurements

The Apple M2 Pro test uses 2,000 entries in the service's lexical order. Localized natural order is applied by the desktop client. Five paired runs each prepare results for eight successive queries, including broad matches, narrower matches, zero results and clearing the search. The two paths return the same ordered file paths and row counts. The prior path reconstructs the earlier filter, sort and snapshot strategy in the same test process.

| Work over eight queries | Range | Median |
| --- | ---: | ---: |
| Filter, sort and build each result | 90.21–94.30 ms | 90.83 ms |
| Filter the ordered snapshot | 31.18–31.98 ms | 31.80 ms |

The timing covers warm result preparation. Initial catalogue read, disk I/O, icon decoding and actual display frame timing are outside this measurement.

## Verification

- The signed app loaded three isolated apps. Its live library placed Studio 2 before Studio 10. With Studio 10 open, searching for Studio 2 left Studio 10 in the detail pane and showed that it was outside the results. Switching to Disk scan kept this exact application and showed its measured size.
- The helper returned one unapproved Trash review for Studio 10.app only. After discard, the bundle selection was cleared. Switching back to the live source checked the same app. Returning to the disk source retained the cleared draft. Clearing search revealed Studio 10 as the selected row. All 12 fixture payloads matched their hashes and the helper ended with no pending reviews or operations.
- The packaged helper passed its separate installed app inspection, review, reset, removal and Undo fixture. The prepared 587 and 588 app signatures both verified.
- The final Swift run passed 999 XCTest cases and 317 Swift Testing cases, with seven fixture-dependent XCTest skips. The existing catalogue-refresh test now checks that an unchanged query result keeps its viewport context and that a query producing a different set of rows creates a new context.
