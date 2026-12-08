# Columns uses the available map width

Build **0.8.266 /512** sizes the chart from the deepest level that fits its current height. A section without visible children extends to the right edge. A section with visible children stays in its own column so those children remain distinguishable. The area keeps its original vertical share and opens the same folder or file.

## Regression checks

The first mounted AppKit case uses 12 folders and 19 files each. At 800 × 600 points it expects 12 full-width folder regions and opens the exact folder by hitting its right side. At 800 × 1,200 it expects all 228 file regions plus the 12 folders, and verifies the exact file from its hit region. The second case pairs a folder whose children are all too small with a neighbor whose two children fit. It checks that the extended region occupies only the first folder's vertical share and leaves the neighboring child accessible.

Both tests failed against the 511 geometry before the fix. The focused run passed 35 XCTest cases and 20 Swift Testing cases, covering accessible bounds, keyboard navigation, contrast, chart resizing, and the map-to-Contents handoff.

## Signed package verification

At its default window size, 512 uses the whole Columns chart for the 12 folder regions that fit. The same 228-file saved scan showed only left-half folder regions in 510 and 511. The 512 capture showed matching colors in the chart and its Contents list, and the expanded root also used the available width.

The live test checked Workspace-11 in Contents, opened Workspace-12 from the chart, expanded the map, and opened Project-19.bin. The detail sheet showed its exact path and Copy location. Escape dismissed the detail, Command-Up returned to the expanded root, and Escape restored Contents with the Workspace-11 selection intact. All 228 authored files, saved metadata, and the saved tree matched their original hashes. The fixture recorded no cleanup operation and its helper exited with the app.

The full Swift run passed 927 of 934 XCTest cases with seven opt-in skips and all 291 Swift Testing cases. The integration sweep passed against the bundled helper. The prepared bundle and the isolated fixture copy passed deep signature verification and their executable payloads matched. Build 511's original bundle metadata and executable hashes still match the previous checkpoint.

These checks cover the chart layout and navigation. Foreground frame timing and trackpad response remain open.
