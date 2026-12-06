# Find cleanup results that need attention

Build **0.8.480 /726** adds **Needs attention** to a mixed result, where a long list can bury a kept file or an action that failed. It shows refused, failed and unprocessed items, plus completed actions whose history entry needs repair. An item intentionally handled as a manual step stays in the full list. The filter is available when it would narrow the displayed results.

The filter combines with file and location search. The summary continues to describe the entire operation, and the file list, outcome totals and closing control keep their positions. The filter works from the recorded result and issues no service request.

## Compare builds 725 and 726

Open each build from the [comparison catalog](native-comparison-catalog.md). Use a disposable folder, start a Trash review for several test files, then change the contents of one file before confirming. In 725 the exception appears within the full results. In 726 check **Needs attention** and search within that subset. For screenshots, the local gallery has the 726 mounted result in light and dark at 820 × 640 pt. It uses a mixed result with 12 Trash actions, one kept file and one unprocessed item.

## Verification

The mounted native tests use the AppKit checkbox to switch scopes with a search active. They verify the exact kept filename, stable summary and control geometry, and unchanged request count. The wider selection passed 41 XCTest cases and four Swift Testing cases covering cleanup, app and duplicate review and operation receipts.

The prepared 726 bundle passed strict signature verification. Both 725 and 726 packaged helpers passed a separate isolated operation with 14 generated files. The changed file kept its new contents. The other 13 files moved to the fixture Trash and returned byte for byte through Undo. Build 726 also passed six signed-helper scan and duplicate checks.

The Mac session was locked during the foreground check. The gallery records mounted native views, and the operation proof exercised the packaged helper in an isolated workspace.
