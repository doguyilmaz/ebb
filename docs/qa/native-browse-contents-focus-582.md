# Browse Contents focus and scroll restoration

Build **0.8.336 / 582** lets users follow a Contents row into the map with the keyboard. Filtering uses a temporary viewport and restores the full list's position when the query clears.

| Before | After | Why |
| --- | --- | --- |
| In 581, tabbing to a Contents control did not supply the map readout with the row's identity. | The row shows a keyboard focus outline, and the matching branch and readout follow that focus. | Users can identify the folder, its size and its share before activating the row. |
| Filtering a scrolled Contents list down to one row overwrote the full list's scroll position. | A new query starts at its first result. Clearing it restores the saved full-list offset for that folder. | Inspecting a match keeps the user's place in the folder. |

The native tests cover Rings, Blocks and Columns, a delayed pointer exit, focus removal, unchanged cleanup selection and no geometry rebuilds. The mounted scroll test covers partial matches, no matches, clearing, folder changes and chart expansion. The existing linked-hover workload verified 1,000 transitions per mode with no geometry builds or repeated stationary publications. Its timings measure synchronous view work.

The foreground checks opened the same 28-folder scan in 581 and 582. Build 581 returned to the top after filtering to one folder. Build 582 restored the exact scrollbar value after clearing the filter and after opening the focused folder and returning to its parent. A live Tab from the filter reached the target row in all three modes and the readout reported its correct name, size and share. Its cleanup checkbox stayed clear. The 28 payload files and both saved scan files kept their hashes, with zero cleanup operations recorded.

The focused Swift run passed 19 tests. The full run passed 992 XCTest and 311 Swift Testing tests, with seven XCTest skips. The exact prepared helper passed the bound-scan smoke test, the delivered bundle passed strict deep verification, and the prior package hashes matched. Physical trackpad frame pacing and spoken VoiceOver remain open.
