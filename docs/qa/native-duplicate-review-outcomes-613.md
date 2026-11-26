# See both outcomes before moving duplicate copies

Build **0.8.367 /613** puts **To Trash** and **Stay in place** side by side in duplicate review. Counts remain visible while inspecting either list. The size beside them refers to the proposed Trash items, which still occupy disk space after the move. A single keeper keeps its distinguishing location in the summary, and all retained paths can be read or copied from the review.

Larger reviews offer independent location searches. A search changes only the displayed rows. It preserves the reviewed set, the other pane, and the acknowledgement. Confirmation is disabled while looking at kept paths. Escape restores the Trash scope and its keyboard focus.

Live inspection also revealed that reusing the full control width for the AppKit field editor let entered text overlap the search icon. The editor now uses the native text area for both edit and select. The mounted regression measured the old editor starting at x = 0 and the corrected editor starting at x = 26, the text area's leading edge.

## Verification

- The macOS fixture hosted the production review in a real sheet with two Trash targets and fourteen retained paths. Two Argent runs passed all 29 steps. Each run found an initially offscreen retained path, returned to the same Trash list, preserved the retained-path query when opened again, and returned on Escape.
- Accessibility inspection confirmed that the acknowledgement and confirmation retained their state and positions. While inspecting retained paths, confirmation remained disabled and the Trash search left the accessibility tree. After Escape, the Trash scope regained focus. Visually inspected dark-mode captures showed the complete path and edited search text without overlap or stacked focus rings.
- Mounted tests check light and dark review layouts, the distinguishing single-keeper path, the legacy plan with no keeper data, exact retained path visibility, and native search editing geometry. The fixture uses synthetic metadata, and its UI walkthrough does not execute the plan.
- The focused run reported 191 XCTest cases with one optional integration skip and zero failures, plus twelve passing Swift Testing cases. The full XCTest run reported 1,054 cases with seven skips and zero failures. Three synthetic scan-completion cases timed out in the accompanying Swift Testing run. All three passed in isolation in 0.35 seconds, and all 321 Swift Testing cases passed on a separate run using the same binaries. The initial timing failure remains recorded.
- The isolated native store test passed against the signed helper from build 613. Only the selected PNG and PDF moved to Trash. Both originals and both unchecked archives retained their bytes. Undo restored the exact paths.
- Build 613 passed strict signature verification and targets macOS 12.0. The interactive walkthrough ran on macOS 26.7.1. Build 612's executable, helper and Info.plist retained their checksums.
- Removed 1.56 GiB of owned build and verification scratch after the fixture and test runners exited.

The completed-result and history screens show the submitted actions and their actual outcomes. The reviewed paths left untouched by choice still need a direct route there.
