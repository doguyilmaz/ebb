# Create Browse Contents rows for the native viewport

The build 780 comparison placed the first wide Blocks response near a quarter of a second. The engine and map geometry had already been measured separately on the same fixture. A new main-thread sample of the prepared 780 app around two wide Blocks entries found 73 and 84 samples in the deepest single hosting-layout branch. Two accessibility focus-responder branches contained 31 and 41 samples. The trace also contains Contents row view work. These are aggregate sampled stacks, with a 1 ms requested interval.

Build **0.8.535 /781** keeps the Contents viewport and moves row scheduling to AppKit. The table hosts SwiftUI only for the rows AppKit asks it to display. The existing row label, byte share, folder or file action, cleanup checkbox and map link stay together. Folder, sort and filter still own the scroll position. A sort or folder replacement lays out its visible rows with the updated data before the next display. Titles that need a second line get additional row height.

The first mounted wide fixture now supplies all 249 entries with fewer than 20 row views installed. The existing linked chart and row test exercises three chart modes, both appearances, allocated and unique size, both directions of the hover link and the same mounted row after a sort. The waiting and ready states compare the actual Contents heading pixels because OCR can assign slightly different boxes around the same rendered text. The fade is clipped to its own bounds after a foreground capture exposed spill into the chart.

The live route also reproduced a retained map highlight after opening a folder, returning to its parent and switching from Blocks to Columns. The new map mode retires hover owned by the preceding chart. An exact Contents row focus remains visible when that row still exists on the new map. The focused test covers both ownership paths.

## Foreground pixel replay

An isolated 16,800-file recorded scan ran against both ad-hoc signed app bundles on Mac14,9, macOS 26.7.1. The instrumented run sampled the map, Contents and toolbar from a 920 × 600 WindowServer stream. A destination map requires at least 10,000 pixels in its band to change by more than 24 levels in one RGB channel. In the measured pair, the map arrived at 245.6 ms in 780 and 130.7 ms in 781. The Contents rows changed on the same frame, with no later per-channel change above 24 in their sampled region. The warm-up pair measured 295.3 and 165.9 ms.

All four replays clicked the exact **Sample 2399** Contents checkbox by its verified window coordinates, then cleared it through Accessibility. Both changes were read back on the checkbox. The app returned to the original folder and kept the original source and saved scan fingerprints. Both package signatures and all seven bound helper checks passed. The final focused run passed 121 XCTest and 60 Swift Testing tests.

[First-frame comparison](../../dist/native/Comparisons/780-781/contents.html) · [Pixel deltas](../../dist/native/Comparisons/780-781/frame-deltas.json) · [Foreground replay](../../dist/native/Comparisons/780-781/verified-pixels-navigation.json)

## Standard navigation and resources

The uninstrumented probe ran three alternating pairs per fixture after warm-up. All 120 measured actions verified their destinations, foreground status, window visibility and unchanged window bounds at the endpoints. The probes compared the same saved scans and file fingerprints. Both owned processes exited after each fixture session.

| Route | First changed frame, 28 files (780 → 781) | First changed frame, 16,800 files (780 → 781) |
| --- | ---: | ---: |
| Enter a Blocks folder | 116.5 → 108.1 ms | 248.0 → 131.9 ms |
| Return to the parent in Blocks | 77.3 → 100.5 ms | 99.8 → 98.0 ms |
| Enter a Columns folder | 64.3 → 79.2 ms | 122.9 → 98.4 ms |
| Return to the parent in Columns | 73.3 → 93.5 ms | 111.0 → 100.5 ms |

The wide Blocks samples range from 233.9 to 249.9 ms on 780 and from 130.4 to 141.6 ms on 781. The primary gain is in the dense folder. Small parent navigation takes around 20–23 ms longer in these samples. CPU goes up during the full ten-action route. The wide desktop footprint peak goes down.

| Fixture | Desktop CPU | Helper CPU | Desktop lifetime peak | Helper lifetime peak |
| --- | ---: | ---: | ---: | ---: |
| 28 files | 1039.6 → 1106.7 ms | 2.26 → 2.10 ms | 54.61 → 55.55 MiB | 8.61 → 8.30 MiB |
| 16,800 files | 1369.2 → 1477.3 ms | 5.15 → 3.57 ms | 71.92 → 60.97 MiB | 11.86 → 12.13 MiB |

These values are per-build medians. CPU is accumulated process time over the measured route. Each peak covers process launch through the end of the route. The frame times use synthetic input and WindowServer sampling. Sustained resource use, physical presentation, VoiceOver traversal and the additional small-fixture CPU and parent-navigation cost remain open.

[Standard samples](../../dist/native/Comparisons/780-781/navigation.json) · [Baseline main-thread sampling runs](../../dist/native/Comparisons/780-781/sample-navigation.json) · [Packaged helper verification](../../dist/native/Comparisons/780-781/final-helper.txt)
