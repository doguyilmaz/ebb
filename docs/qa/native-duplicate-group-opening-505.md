# Open large duplicate lists as group headers

November 25, 2026. Prepared app **0.8.259 /505**.

Groups starts with the group headers for results above 128 groups or 512 copy paths. This follows the size of the search result, so narrowing the filter leaves the same opening behavior. Expanding a group builds its copy rows. Explicit expansion and collapse choices survive filtering and switching to Compare. Smaller results continue to open with their copy rows visible.

## AppKit measurement

Each harness links the corresponding desktop source in a debug build. It lays out the native outline in an offscreen 1100 × 560 AppKit window, opens groups of three copies, then reapplies the list with one third of the groups filtered out. Each run discards the first iteration and measures seven. The paired runs reverse execution order. The table reports the midpoint of the two run medians.

| Groups | Initial rows in 504 → 505 | Opening 504 → 505 | Filtering 504 → 505 |
| ---: | ---: | ---: | ---: |
| 72 | 288 → 288 | 16.30 → 16.42 ms | 16.66 → 16.64 ms |
| 144 | 576 → 144 | 20.42 → 4.14 ms | 18.84 → 4.68 ms |
| 600 | 2400 → 600 | 50.79 → 4.93 ms | 34.30 → 5.31 ms |
| 1800 | 7200 → 1800 | 177.87 → 6.97 ms | 72.16 → 7.19 ms |

The measured filter step prepares the already matched rows. The query, engine work, window compositor and input-to-display latency have separate costs.

## Verification

- Native tests verify 140 headers on entry, three added rows when one test group expands, the selected keeper, restoration after filtering and after remount, and the explicit collapse preference.
- The signed app opened a real scan with 140 groups and 280 files. Project 042 stayed collapsed when filtered down to a single result. Opening it showed its two copies. The archive keeper and the open group survived Compare and a different filter. After explicit collapse, another round of filtering preserved the collapsed state.
- The filtered review contained only Originals/Project 042.txt and identified Archive/Project 042.txt as the retained copy. Discard returned to the same result. All 280 file hashes and the saved scan matched. No live cleanup was recorded.
- The full Swift run reported 927 XCTest cases with seven opt-in skips and zero failures, plus 284 Swift Testing passes. The exact bundled helper passed native smoke. Strict signatures for the prepared 505 and isolated fixture passed, and the prior 504 app executable, metadata and helper hashes matched.
