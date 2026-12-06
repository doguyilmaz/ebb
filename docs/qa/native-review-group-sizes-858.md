# See the size of each action in a mixed cleanup

Build **0.8.612 / 858** puts the item count and recorded size estimate on each applicable action heading in a mixed cleanup review. The action-wide estimate is visible at the start of that group, beside the action and its recovery context. The total at the top still describes the full review.

| Before | After | Why |
| --- | --- | --- |
| The summary showed one size for the full review and rows listed individual sizes. | The Trash and permanent-deletion groups show separate estimates. | Readers can see how much belongs to each action. |
| The action heading looked the same while the list was filtered. | A filtered heading says how many matching rows are shown and displays their estimate. | The estimate follows the visible items while the confirmation describes the full plan. |
| Protected items and tools appeared in the same list of proposed actions. | Their group headings show counts. File-size estimates are confined to the groups that move or delete items. | Protected items and tools do not contribute to a file-size estimate. |

The estimate comes from the prepared plan. Files moved to Trash continue using disk space. A search that hides an action without Undo keeps confirmation disabled and offers a return to the full list.

## Verification

- The final focused run passed 53 XCTest cases. Mounted light and dark checks use a 640-point mixed review, verify the filtered estimate and the full action count, and compare the confirmation button and list heading positions. Model checks exercise protected, zero-size and tool entries.
- The dark 857 reference and the light and dark 858 copies each prepare 12 exact Trash paths with 12,582,912 bytes and one permanent-deletion path with 4,194,304 bytes using the packaged helper. The replays use macOS Accessibility input. Searching for one Trash item hides the permanent target while the button still identifies 13 actions and cannot confirm. On 858 the filtered group reports one shown and 1 MB estimated. Revealing the full list re-enables the acknowledged review. The permanent target's detail gives its exact location. Discard preserves the generated files and the recorded scan, and no UI operation is executed.
- Strict bundle signature verification and seven packaged-helper checks passed. All app and helper processes used for the replays exited.

Spoken VoiceOver and physical frame pacing remain separate checks.

[857–858 walkthroughs](../../dist/native/Comparisons/857-858/review.html) · [Run evidence](../../dist/native/Comparisons/857-858/verification.json)
