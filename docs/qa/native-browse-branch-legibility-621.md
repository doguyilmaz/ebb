# Browse branch legibility and parent navigation, build 621

Blocks and Columns distinguish files within a branch by varying its tint and brightness. The parent surface and its Contents swatch retain the branch color. Compact labels shorten through the middle to keep more of the filename ending visible. Age still uses its time scale.

Pointer or keyboard focus outlines the exact area and highlights the matching Contents row. Other labels retain their original contrast. When the same rectangular map returns to its direct parent, it outlines the folder just left and links the readout and Contents before accepting new pointer input. That return uses the existing viewport and displays the new shapes in their final positions. The cleanup draft stays independent of the highlight.

## Verification

- The build 620 baseline used one fill for three adjacent fixture files in all eight combinations of mode, width and appearance. Returning to the parent lost the earlier branch and started a path morph in both rectangular modes.
- The fixture uses a nested group of 19 files under a long Turkish and Japanese folder name. The mounted tests cover 1112- and 1292-point layouts in light and dark. They inspect distinct fills, the exact focus outline, unchanged opacity and matching Contents feedback. The earlier width, navigation, hit-testing and contrast tests continue to cover all three map modes.
- The navigation regression checks the previous folder's highlight and linked readout on returning to a direct parent. It also checks that a new scan revision clears the old highlight and that returning does not alter the cleanup selection.
- 39 focused XCTest cases and 24 Swift Testing cases pass on the final source. The benchmark uses four paired runs with alternating order. Each run exercises 600 highlight changes and 30 folder round trips per mode on the same dense fixture. Highlight work performs no geometry rebuilds.
- The final 621 bundle passes strict signature verification. Its packaged helper passes five owned-fixture checks for bound scan, rescan, saved results, changed-folder refusal and explicit recovery. The 620 package's executable, helper and metadata match their saved hashes.

| Synchronous p95, median of four runs | Build 620 | Build 621 |
| --- | ---: | ---: |
| Blocks highlight | 18.40 µs | 10.06 µs |
| Columns highlight | 15.88 µs | 10.39 µs |
| Blocks folder round trip | 12.93 ms | 8.57 ms |
| Columns folder round trip | 5.50 ms | 3.84 ms |

The initial outline recalculated its ink during pointer movement. The final map computes contrast and branch tints while preparing the layers. A highlight updates only the previous and current rectangular outlines.

## Coverage limits

The comparisons use mounted AppKit renders. The timing probe measures synchronous view work. Trackpad frame pacing and spoken VoiceOver need separate foreground verification. The single-folder Columns fixture still dedicates half of the map width to the parent.
