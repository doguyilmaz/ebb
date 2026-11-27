# Stay in the current Browse file list

Build **0.8.449 /695** puts **Stay here** beside the opening status when Browse holds a verified file list. The action cancels the chart and file requests for that opening and restores the original folder and cached map. When the list query still matches, the same native table accepts input immediately with its original rows. A newly changed filter needs a matching read before the table accepts input. A filter refresh identifies retained results as an updating list.

The cancellation is scoped to the requested destination, scan and connection, and the page request that produced the action. A late reply cannot replace the restored folder. An action retained from an earlier opening cannot cancel a subsequent opening of the same destination. The restore path keeps the cleanup draft separate from table navigation.

## Verification

The hosted native regression covers live List, recorded List and Large files. It holds the destination file reply until after the destination chart has arrived. Each mode retains its original, read-only table with the pending folder and **Stay here** visible. Cancellation restores the original map, enables the same table and keeps its panel geometry and selected paths. Only the two expected file reads have started. The old reply is then released. A new request to the same destination can still finish normally.

All 34 focused XCTest cases passed. The hosted waiting-state capture also exposed that the window footer was showing the incoming map's folder beside scan-wide totals. The follow-up keeps that footer tied to the scan source.

The prepared bundle passes strict signature verification. The signed helper and application started against a bound, isolated fixture. Two source files and both saved scan files kept their hashes and operation history stayed empty. macOS reported the console locked and the desktop capture could not acquire the window, so the foreground button press is still unverified on this package.

## Scan location in the window footer

Build **0.8.450 /696** labels the left side of the Browse footer with the scan location. The file count and free-space figure at the other end are scan-wide. The heading and breadcrumb above the table identify the open folder. The in-pane opening message identifies the requested destination.

During a held file response, after the destination map arrived, the left footer rendered pixel-identically to its state before opening in all three file modes. The captured 695 and 696 states are in the local comparison catalog. The updated focused run passed 38 XCTest cases and 11 Swift Testing cases.
