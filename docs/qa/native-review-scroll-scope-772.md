# Keep the reading position after filtering a removal review

Build **0.8.525 /771** could reset the Apps removal review to its first row after the filtered rows were already visible. It used a delayed SwiftUI anchor lookup inside the lazy list. A scroll immediately after the first filtered frame could land before that lookup and then be overwritten.

Build **0.8.526 /772** resets the native clip only when the displayed result query or attention filter changes. The rows get a new identity for that result so SwiftUI's row anchoring cannot move the new viewport down. The scroll view stays mounted. While a background search is pending, the last accepted query continues to own its list and position. Opening **Outside this review** or Details keeps the current result and reading position. The hidden scroll surface also leaves native accessibility until it is visible again.

## Mounted reproduction

At 820 × 640 points, the test scrolls the unfiltered list, enters a query, verifies the first filtered frame starts at the first match, and immediately scrolls again. Build 771 returns to offset zero on the next update in both appearances. A direct clip reset that reused the SwiftUI row identities left the first filtered frame 38 points down. Keying the rows to the accepted result and resetting the clip together passes both assertions.

The keyboard replay then opens the outside locations, verifies Return sends no approval or execution, and returns to the same mounted scroll surface. It checks the exact displayed rows and their painted positions, retains both searches and verifies that confirmation from the actual review still sends the expected fixture requests. The replay modifies no files.

[Before and after captures](../../dist/native/Comparisons/771-772/review.html).

## Verification

The full XCTest run reported 1,199 cases with seven optional skips and zero failures. The Apps regression passed inside that run as well as in isolation. An explicit serial run passed all 365 Swift Testing cases. Both prepared app bundles passed strict local signature verification, and the 772 helper passed seven packaged checks covering bound storage, review, duplicates and source recovery.

The three scan-event tests also passed in an isolated parallel run. The earlier timeouts occurred with the whole Swift Testing suite running in parallel. That configuration was outside this check.

The captures and AppKit assertions verify content, geometry and position in a mounted native window. They do not measure display presentation or VoiceOver speech. [Verification record](../../dist/native/Comparisons/771-772/verification.json).
