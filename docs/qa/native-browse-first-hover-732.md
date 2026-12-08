# Connect the first Browse map to Contents

Build **0.8.486 /732** links the first visible Browse map to Contents and the footer readout. This includes the verified Storage map shown while Browse requests its own detail. A chart highlight identifies its matching row and shows the folder path and size below the chart. Hovering the Contents row highlights that folder in the chart.

The handoff is confined to the visible folder and the current connection. A different destination cannot borrow the Storage root. A failed child read can keep the linked root visible, while a scan invalidation retires the old link. When detail arrives, the same native map refines in place and the previous link retires.

## Comparison

The mounted fixture keeps the detailed map request pending. It highlights `Projects` on the first map, captures the workspace, then moves focus from the `Library` row back to the chart. Both builds use the same 1200 × 740 point fixture. [Open the Blocks and Columns captures](../../dist/native/Comparisons/731-732/browse.html).

The 731 source failed 12 assertions across Blocks and Columns. The chart outlined Projects, but Contents and the footer remained idle. Hovering Library in Contents left the chart focused on Projects. The regression checks both directions, the path shown below the chart, the map identity and bounds across the detailed response, and the cleanup draft. Hovering leaves the geometry build count unchanged.

## Verification

The final run passed **58 XCTest cases and 24 Swift Testing cases**. The prepared app passed strict local signature verification. Its packaged helper passed six bound location, scan, replacement and duplicate checks.

The dense debug component probe ran 2,000 hit queries per mode and recorded zero geometry builds during the queries. It also sampled highlight work and synchronous child and parent transitions. The captures use separate fixture responses for scan-wide counts and folder contents. [Raw component samples](../../dist/native/Comparisons/731-732/component-timing.json).

The console remained locked and the main display was asleep during verification. The recorded component samples exclude display presentation and physical pointer delivery. First-frame latency, frame pacing and sustained desktop CPU and memory remain open.
