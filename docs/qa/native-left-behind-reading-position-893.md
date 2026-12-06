# Returning to a populated app watch

Build 893 remembers the top visible application and the offset into its row when leaving Apps → Left behind. A passive return restores that position. A change of search or an explicit return to a reviewed app can reveal the intended selection. Stopping the watch drops its saved reading position. Only a list position is restored. Removal still needs a current file inspection.

A separate review-return test supplied an older bundle identifier at a path occupied by another observed app. Build 892 selected the other app. Build 893 checks the reviewed path and the known bundle identifier, keeps the selection empty after a watch refresh and lets the user explicitly select another app. Older reviews can supply the identifier from their review item. When both sources lack the identifier, the user can pick an app manually. [Unavailable review destination](../../dist/native/Comparisons/892-893/identity-mismatch.png).

## Native verification

The mounted watch at its supported maximum of 128 records lost a 5,897 pt scroll position on 892. On 893 the table restored the offset to within half a point, retained its selected app and mounted fewer than 32 rows. Returning from the Updates tab retired the old file proof. An explicit return to the reviewed app then brought its selected row into view.

The focused run passed 75 XCTest cases and 23 Swift Testing cases. The separately gated integration case passed with the signed helper. It checked FSEvents observation, foreground handoff, initially empty file selection, reviewed data-only Trash and Undo, and stopping the watch. [Helper verification](../../dist/native/Comparisons/892-893/watch-trash-undo.json).

## Packaged navigation with real observations

The probe staged isolated copies of the release apps, started a session watch, then moved 128 generated app bundles out of its watched Applications directory. It waited for all 128 observations in the native table. The macOS accessibility scrollbar moved to 36%, 75% and 53%. After each scroll, the probe opened Updates and returned. Every generated Info.plist retained its hash. No host applications were moved. [Per-run visible rows, scrollbar values, timings and process counters](../../dist/native/Comparisons/892-893/populated-watch.json).

| Build | Returns to the same visible rows | Median table availability | Desktop CPU per three returns | Peak sampled desktop RSS |
| --- | ---: | ---: | ---: | ---: |
| 892 | 0/6 | 57.3 ms | 0.57 s | 143.2 MiB |
| 893 | 6/6 | 61.5 ms | 0.58 s | 144.5 MiB |

Table availability measures time from the accessibility button action until the complete 128-row table can be queried, including the probe's polling delay. The final two fresh launches of each build each contributed three returns. CPU includes all three scroll and navigation cycles in a launch. RSS is the median of two per-launch maxima sampled approximately every 25 ms. Physical wheel-to-display frame pacing and long-session memory behavior require separate measurements.
