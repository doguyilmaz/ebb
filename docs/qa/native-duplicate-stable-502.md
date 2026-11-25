# Keep Compare fixed when the search target changes

November 25, 2026. Prepared app **0.8.256 /502**.

The regular Compare view keeps its two panes and native copies table in the same place for all-file and reference-file results. The left rail shows the matching files and filters during an all-file search. A reference result uses that rail for the exact source file, location and Finder action. Enlarge uses the full comparison workspace for both search types. Escape brings back the regular comparison.

## Drawing observations

Using the same authored files, signed 501 initially displayed its reference result. On returning to all-file results, the capture omitted right-side review, location, metadata and row controls that were present in accessibility. Clicking one copy restored its row. The standalone fixture linked to 501 reproduced the reverse omission with an inactive, non-key, occluded window. With keyboard activation, a separate 501 fixture run recorded an active, key, unoccluded window and showed the controls in the reverse capture.

Signed 502 showed the expected controls in both result captures. The divider and title at the left of the comparison stayed in place across the 1380 × 900 captures. Both 680 × 680 PNG previews loaded and remained visible after enlarging. The native location disclosure showed the recorded source, Escape restored the regular view, and the reference review contained both exact extras. Discard cleared the review. All five input hashes and the saved scan matched, with no live operation log.

The standalone 502 fixture also showed the controls in both directions while inactive and during the later active, key, unoccluded control. The existing fixture records AppKit state at the start of the transition and on each window display callback. Two captures with visually active chrome still reported occlusion. The record is used to establish state, and the captures establish the visible content at their sampling times.

## Timing and automated verification

| Active, key, unoccluded fixture at 1000 × 772 | Transitions | Display callback intervals | Median | Longest |
| --- | ---: | ---: | ---: | ---: |
| 501 | 4 | 28 | 16.67 ms | 21.02 ms |
| 502 | 4 | 28 | 16.67 ms | 35.79 ms |

The timing loop ran after Swift tests finished, alternating directions twice. It measures window display-link timestamps, with eight callbacks sampled per transition. A broad transition in 502 had the longest interval. These samples leave physical first-frame composition and whole-app frame pacing open.

The native continuity test verifies the same copies table, enclosing viewport and frame across four result changes. The reference layout test covers both appearances, two widths, search-progress states and full-width enlargement, including the previously required pane separation in the enlarged view. Full verification reported 920 XCTest cases with seven opt-in skips and zero failures, plus 284 passing Swift Testing cases. The exact signed helper passed native smoke, including retained-copy recheck, Trash and exact-byte Undo. The 501 package hashes matched and the 502 signature passed.
