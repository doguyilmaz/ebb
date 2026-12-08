# Branch identity in Browse

Build **0.8.325 / 571** uses the same 12-color branch palette in Blocks, Columns and their Contents list. Folder order, size mode and filtering use the original branch slots. Rings keeps its eight-color cycle. Age still uses its continuous scale. Build **0.8.326 / 572** also corrects size text measurement in the map readout.

| Before | After | Why |
| --- | --- | --- |
| In the 570 Studio scan, Workprints and Graphics shared a color. Production and Client Work shared another. | Each of the 12 visible branches has its own swatch in the map and Contents. | Similar-sized folders are easier to trace to the corresponding row. |
| Blocks gave a folder a branch header even if its nested items had no drawable area. | A folder with no drawable children uses the terminal layout, including its size where the tile has room. | The chart shows the space as belonging to that folder and leaves the folder available to open. |
| Focusing a zero-byte Contents row could return the chart readout to its idle hint. | The readout shows the item's exact name, 0 B, and which size mode leaves it without a chart area. Zero-byte row icons are neutral. | Empty folders and files with no size in the chosen mode still have a recognizable place in the list. |
| Mounted light and dark captures abbreviated “500 bytes” to “500…tes” even with room in the readout. | The value uses its measured single-line width plus the AppKit text insets. The footer stays in place. | The number and unit are visible together at the workspace minimum. |

The regression fixtures exercise both appearances, all three drawing modes, a scan at `/`, and a folder whose child has allocated bytes but no unique bytes. They check branch-to-row color slots, terminal folder labels and hit targets, and the zero-byte readout and path.

## Foreground and performance checks

Two isolated packages opened the same saved Studio scan with 25 files. The 571 Columns capture shows the new branch hues next to their corresponding Contents folder icons. In Blocks, opening Workprints from the map and going back to Studio preserved the chart mode. Expanding and closing the map restored Contents with its checkboxes clear. Choosing the zero-byte Other items summary opened List, where Empty Notes was visible. The zero-byte hover's text was verified in the AppKit test because the desktop automation did not deliver the pointer event to the row. All 25 fixture hashes and the saved scan metadata and tree matched afterward.

The focused 571 tests passed 30 XCTest cases and 22 Swift Testing cases. The existing dense fixture exercised 2,000 hit queries per mode without a geometry rebuild. In the debug run, p95 was 134 µs for Blocks and 55 µs for Columns. This measures synchronous hit queries. Foreground trackpad frame pacing still needs measurement. The 571 package passed strict deep signature verification and its exact helper passed the bound scan and explicit recovery smoke test.

The complete 571 Swift suite passed 982 XCTest cases and 309 Swift Testing cases. Seven opt-in XCTest cases were skipped. The final 572 bundle opened Browse and Blocks with the same 25-file scan. Its signature and packaged helper passed the same checks. The 570 and 571 comparison bundle files matched their recorded hashes.

Build 572 passed 36 focused XCTest cases and 22 Swift Testing cases after the caption change, including the existing Duplicates metadata layout tests. The mounted caption test recognizes the full `500 bytes` string by OCR after focusing a zero-byte row in both appearances. Reviewed workspace renders show the full units without shifting the caption, map or Contents.

Cleanup removed 1.82 GiB of owned build and test scratch, plus the three isolated QA preference and cache domains. The prepared applications remain available for comparison.
