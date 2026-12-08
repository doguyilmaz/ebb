# Cleanup selection and read recovery

Build **0.8.198 /444** keeps the action shown when a Cleanup context menu opens. Selecting an already checked item leaves it checked. Keeping an unchecked item leaves it unchecked. A menu stops applying when its result, list, filter or ability to make changes is superseded. The outline can keep the previous rows visible during a refresh.

| Before | After | Why |
| --- | --- | --- |
| The menu toggled whichever items the row key named at activation | The menu retains the named action and requires the same list and scope | A changed selection or category cannot reverse or redirect the command. |
| A failed read used a workspace alert and could resemble an empty filter | Cleanup offers a retry in the pane and identifies the previous list when available | People can distinguish a data-loading problem from a search with no matches. |
| A filter with no matches gave general guidance | Clear filters restores the list and preserves checked items | The user can resume the review in the same workspace. |
| An empty scan and an empty search used the same label | The empty scan offers Browse this scan | A completed scan still provides a way to explore its files. |

The baseline failed three assertions across two AppKit menu tests. The corrected tests pass, including an identical row in a different scan, a filter change, and a failed then recovered read. Mounted light and dark checks cover a completed empty scan, an empty filter, a failed read and retained rows with disabled review controls.

The full Swift suite executed 845 XCTest cases with seven optional skips and zero failures. All 263 Swift Testing cases passed. The 10,000-item outline regression retained its scroll position and highlight after refresh with nine mounted name cells.

The foreground native test used the current Swift source with the 443 helper and an isolated demo folder. It scanned the folder, opened Cleanup from Storage and checked the demo installer. An empty search kept the selection count and Clear filters restored the seven rows. The native Keep and Select commands cleared and restored that one check. Review selected opened a single Trash action for the exact installer. Review later preserved the selection. All 20 original fixture inputs matched their hashes. The closed QA workspace was removed.

The 444 comparison bundle passed strict signature verification. Its exact bundled helper passed the native integration smoke, including approval, kept targets, receipts and byte-for-byte Undo in an owned demo directory. The 443 bundle’s executable, helper and version metadata matched their pre-build hashes. Product-wide visual acceptance and physical frame pacing remain open.
