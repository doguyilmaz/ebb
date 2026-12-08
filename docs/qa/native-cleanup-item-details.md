# Cleanup categories and item details

Prepared **0.8.180 /426** from `4fa7471`.

The previous inspector was mounted at 690 × 547 points with long explanation and impact strings and one recorded location. The initial viewport showed the explanation and left the action type and recorded file below the fold. The regression reproduced with three missing-text assertions. The updated viewport passes those assertions.

| Before | Now | Why |
| --- | --- | --- |
| Category and item rows competed for attention with similar labels and clipped descriptions. | Groups have a distinct symbol and count. Child rows are indented and show their safety or review state. Sizes share a column. | A user can find the right group, read its items and compare sizes in one pass. |
| The full explanation preceded the operation and locations. | Overview starts with the operation and its effect. It shows a short reason and up to two recorded locations. Locations has the full list. | The destination and action type are visible before the user starts a review. |
| Full explanations, evidence and actions occupied the same scroll surface. | Details contains the full selectable explanation, action context, evidence and notes. The review footer stays in the same place. Browse file findings use the same summary and offer Full details inline. | The first view can be scanned quickly and the original information is available when the user needs it. |

Native outline focus and review checkboxes are independent. Choosing another row while reading Details returns to Overview. The review continues to use the existing finding IDs and confirmation flow. The Locations list retains the exact paths and Finder actions.

## Readability across workspaces

This pass inspected the source for the same long-text and hierarchy problems across the workspaces, and reviewed mounted renders of Apps, Homebrew, Duplicates and Settings. The Cleanup and Browse finding changes are in this checkpoint.

| Surface | Observation |
| --- | --- |
| Storage | Scan comparison and category breakdown are behind a disclosure. Opening that disclosure swaps the dashboard into a scroll container. Check for a jump at that transition separately from the Storage → Browse handoff. |
| Browse | The file summary and location already have their own slots. Finding headings now fit two lines and the expanded finding starts with its action and short explanation. |
| Apps and background services | At 610 × 540 points, a selected app shows only three complete rows from the file list before the fixed review footer. File evidence separately places size and source below a scroller of explanations and locations. The next test should see how much room the header leaves for everyday file review and whether the effect and exact location are easy to find together. Background services already separates inferred app references into a disclosure. |
| Homebrew | At 554 × 550 points, the long installed-version fixture wraps to seven lines, displacing the description control below the first viewport. The four-line description cap and 220-character button threshold are also independent. Verify that descriptions below that threshold can still be opened when they wrap beyond four lines. |
| Duplicates | The 1112-point comparison keeps both full child rows, the kept-copy label and the per-file size visible. The saved-result fixture presents `4 MB each` and `0 B recoverable` in different places. Check whether users can distinguish file size from space they can actually recover, especially when switching between Compare and Groups. |
| Settings | The 720-point Scanning render gives parallel-worker settings equal emphasis with common size and age thresholds. Its footer explains appearance and menu bar changes even though the page is about scans. Validate row priorities and page-specific save feedback at this size. |

## Validation

The full Swift suite passed 1,066 tests before the final tab alignment, with seven opt-in tests skipped. The final source passed 68 focused tests covering Cleanup, navigation, Browse file detail and the mounted readability samples. The tab-position regression compares the painted Overview, Locations and Details labels at one and 10,000 locations. The 10,000-item native outline retains its highlight and scroll offset after metadata refresh with nine mounted name cells. The full-list path and approval boundaries, ignored items, and personal and system action overrides are covered by the focused tests.

The layout checks mount the production views in AppKit and include light and dark appearances, long titles, large location counts, category expansion, disconnection and ignored or guidance-only items. Foreground pointer, VoiceOver speech and frame pacing were outside this checkpoint’s validation.

The exact packaged helper passed a bound scan and rescan with a home-relative finding, refused a replaced root and preserved the saved result. The removed-app probe rejected an unapproved review and preserved historical LaunchAgent definitions. The approved plan moved two owned targets to Trash and Undo restored their exact bytes. Reinstallation and dismissal both invalidated stale authority. The probes cleaned their owned fixtures.

Strict app signature and version checks passed. All 760 fingerprints across 152 earlier comparison apps matched. Removing this checkpoint’s test and release scratch released 1,093,955,584 allocated bytes.
