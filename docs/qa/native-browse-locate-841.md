# Show a chart item in Browse Contents

Build **0.8.595 / 841** adds **Show in Contents** to the chart’s contextual menu. **Show Branch in Contents** locates the top-level folder represented in the current Contents list when the chosen tile is nested. With the map focused, **Shift–Return** locates the highlighted item or branch. Ordinary Return keeps its existing action.

| Before | After | Why |
| --- | --- | --- |
| Hover can link rows already in view | The explicit command scrolls to the row and gives it focus | Locate a small or distant branch without making pointer movement scroll the list |
| The corresponding row can be filtered out | The command shows one extra row marked **Outside filter** and retains the matching results and count | See the branch without losing the query |
| The chart inspector is hidden in expanded view | The command returns to Browse Contents and focuses the branch | Resume in the map’s current folder |

Editing the filter or changing folder retires the temporary row. The command leaves the cleanup draft unchanged. Chart generation and current workspace checks reject actions from a retired map.

## Signed walkthrough

The local fixture has 21 folders. A nested file in Zulu Workshop remains in the chart while **Panel 01** is the only Contents match. Build 841 opens the nested file’s native context menu, locates Zulu Workshop, focuses its row, and keeps the match count at **1 of 21 map entries**. The focused row opens the folder and the chart footer returns to Documents with the original query. The Contents region keeps its measured bounds. The walkthrough used Blocks at 1200 × 792 in light appearance and Columns at 1380 × 900 in dark. The baseline 840 captures use the same filter and corresponding appearances.

All fixture files and saved snapshot files kept their content, inode and modification time. The replays created no plans or cleanup operations. Both builds are locally signed. Seven packaged-helper checks passed on 841.

The focused run passed 21 XCTest and 19 Swift Testing cases. AppKit tests cover the keyboard shortcut, native menu routing and rejection of a retired action in Rings, Blocks and Columns. Mounted Blocks and Columns tests verify no scroll or geometry rebuild on passive hover, exact offscreen row focus on request, unchanged bounds, and return from the expanded map to the focused Contents row. The expanded handoff was verified in the mounted window. Physical trackpad pacing and spoken VoiceOver remain open.

[840–841 comparison](../../dist/native/Comparisons/840-841/comparison.html) · [Replay results](../../dist/native/Comparisons/840-841/verification.json) · [Packaged-helper checks](../../dist/native/Comparisons/840-841/helper.txt)
