# Browse Contents ordering and filter scope

Build **0.8.452 /698** remembers the Contents scroll position for each folder and ordering. A newly chosen ordering opens at its first row. Returning to an earlier ordering restores its position. Searching starts at the first match, and clearing the filter returns to the saved unfiltered position. The scroll view remains mounted as results change.

The filter footer shows the matching count out of the map entry count. **Search file list** opens the same folder with the same query, where more files may be listed. Both footer states keep their height.

## Compare 697 and 698

In both builds, open Browse → Blocks or Rings and navigate to the same saved folder with enough items to scroll. Keep the window size and appearance the same.

1. Scroll Contents under **Largest first**, then switch to **Name**. Scroll to a different position there and switch back.
2. Search for a name that has a few matches, then for a name absent from the map. Observe the count, footer position and retained checked paths.
3. Clear the filter and reopen the first folder after visiting another. Check that the selected ordering resumes at its earlier row.

The comparison catalog links both prepared apps and the light and dark native renders of the new footer. The rendered fixture has five map entries and uses a 360-point pane for the filtered case.

## Verification

All 33 focused XCTest cases and eight Swift Testing cases passed. The mounted Contents test checks the same AppKit scroll view across sort and filter changes, restoration across folders and chart expansion, and preservation of the selected path. The projection tests check the order, palette, paths and refreshed protection metadata. The prepared app passed strict signature verification and its helper passed five bound-scan smoke checks.

The 250-entry debug fixture compared a fresh sort and filter against the cached projection on the same in-memory map. Each figure is the median of five 100-read batches.

| Workload | Fresh projection | Reused projection |
| --- | ---: | ---: |
| Repeated unfiltered reads | 3,007 µs | 0.76 µs |
| Alternating four queries | 1,941 µs | 275 µs |

The figures measure row construction, ordering and filtering. Foreground pointer, scroll and frame pacing measurements remain open because the console was locked.
