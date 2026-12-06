# Review the selection from Browse

Build **0.8.293 /539** puts the review action below the Browse results. Checking a row keeps the control in place and shows the scope of the draft, including checked paths from other folders and suggestions checked in Clean up. The same action and scope sit below the maps and file tables. The status bar keeps the scan's file count and free space visible while the local action is available.

| Before | After | Why |
| --- | --- | --- |
| The next action appeared as a small link in the global status bar. | **Review selection…** stays at the end of the workspace footer. List suggests using the file checkboxes before a selection exists. | The next step is visible where users make the selection. |
| A single selection total combined paths and cleanup suggestions. | The summary and the button's accessibility value identify both sources. | A draft can include choices beyond the currently displayed folder. |

The button captures the current scan-bound request and connection. A changed draft or a navigation away from Browse stops the handoff before submission. The existing review checks the exact targets and proposes the actions.

## Layout and interaction

The mounted native checks cover 1,112- and 1,292-point widths in light and dark appearance. A file checkbox creates a selection, then the fixture adds a path from an earlier folder and one cleanup suggestion. The same table and bounds are retained. The scope is readable in List and Rings. Folder details, the local action and the workspace remain aligned while the map loads. The initial inline scope was clipped in the inspector footer. A dedicated line above the button resolves that at both widths.

## Foreground macOS walkthrough

The isolated QA copy used the same desktop sources and the packaged 539 helper. It started with a saved scan of an owned fixture containing two files named `Harbor Master.mov` in different folders, one unrelated file and one cleanup location.

| Step | Observed result |
| --- | --- |
| Open Cleanup from Storage and check the App caches suggestion. | The cleanup panel warns of the suggested permanent action. Browse shows one suggestion in the review scope. |
| Open Projects in Rings and switch to its file list. Check `Harbor Master.mov`. | The nearby button shows one Browse choice and one suggestion. |
| Open the review. | The helper prepares two exact items. `Projects/Harbor Master.mov` is ready for Trash. The top-level `Transient Renders` location stays in place. The other `Harbor Master.mov` is outside the review. The acknowledgement starts unchecked and the confirmation is disabled. |
| Discard. | The review closes, the same list and draft return and the file remains checked. Both selections can be cleared and Storage reopened. |

The Argent macOS recording `qa-browse-selection-539` passed two consecutive 46-step runs with ten destination readiness checks and zero warnings. The isolated run restored its initial dashboard and cleared both selections. The four payload hashes match and the helper reports zero active reviews and operations. The temporary recording relied on the owned QA bundle and scan.

The full Swift run passed 954 XCTest cases and 301 Swift Testing cases, with seven opt-in XCTest cases skipped. One opt-in case passed separately with the packaged helper and verified selected-folder previews, exact keeper review, and Trash and Undo on owned files. The prepared app and helper passed strict signature verification. Build 538's executable, helper and Info.plist matched their recorded hashes. The packaged helper also passed the selected-location scan, replaced-source refusal and explicit recovery checks. Physical frame pacing and spoken VoiceOver navigation remain open.
