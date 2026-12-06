# Reopen the branch you came from in Browse List

In **0.8.524 /770**, List highlights the folder just left when moving up one level. A breadcrumb can skip several levels, and that return lost the highlight. In a directory sorted by size, the containing branch could stay well below the initial viewport. Rings, Blocks and Columns already provided an orientation cue on the equivalent return.

Build **0.8.525 /771** uses the same path rule for all four modes. On return to an ancestor, List highlights the direct child containing the folder just left and makes its row visible if it was offscreen. Return on the highlighted table row reopens that exact branch. The cleanup checkboxes are independent of the navigation highlight. The hint is scoped to the current scan, connection, directory revision and live or recorded source.

## Mounted verification

The test starts three levels below the ancestor and holds the destination List reply while the map arrives. The previous rows stay visible in the same, read-only AppKit table. Once the reply arrives, the table keeps its frame and shows the exact long-name folder below 100 larger siblings. The test then opens that branch with the table’s native Return handler and checks that the original cleanup draft still names the same file. The two runs use a 1200 × 740 point live list in dark appearance and a 1380 × 740 point recorded list in light appearance.

The baseline failed the branch assertion in both runs. The mounted captures use fixed scan-wide summary fixtures and test the exact viewport, row identity and action. They do not measure physical display pacing.

[Before and after captures](../../dist/native/Comparisons/770-771/browse.html).

## Package and regression checks

The focused run passed 62 XCTest and 16 Swift Testing cases. It includes all three chart modes, the directly adjacent parent, lexical service paths and the table’s scroll, file actions and findings selection behavior. The one-level return fixture verifies that a scan replacement, a directory refresh or a live-to-recorded scope change cannot carry the old hint into the new result.

Both packages passed strict local signature verification. The 771 helper passed the seven packaged checks for selection, scan and rescan, review, duplicates, source replacement and recovery.

The full XCTest run reported 1,199 cases, seven optional skips and one failure. The Apps removal review scroll test reported a zero scroll offset after filtering. The same test passed in isolation from both 770 and 771 source. The full run's failure remains open because the isolated reruns do not establish its cause.

The parallel Swift Testing pass recorded three connection timeouts in `ScanCompletionEventStormTests`, matching an [earlier observation](native-app-review-scopes-718.md). All 365 Swift Testing cases passed in the explicit serial rerun, including all three event tests. The parallel failure mode remains open. [Verification record](../../dist/native/Comparisons/770-771/verification.json).
