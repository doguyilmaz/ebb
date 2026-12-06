# Show irreversible cleanup targets first

Build **0.8.564 / 810** opens mixed cleanup reviews with permanent actions first, followed by cleanup tools and other actions without Undo, Trash moves, and kept items. The linked counts follow the same presentation order. Execution and approval use the original plan and indices. Completed operations follow their own display order.

The action shortcuts use ebb’s focus indicator for keyboard navigation. The first shortcut receives no automatic ring when the review is opened by pointer on the tested macOS version.

## Compare 809 and 810

Prepare a review with several Trash moves and a single permanent cache target. In 809, the Trash rows take the first viewport. The footer warns of permanent deletion, and the permanent count can jump to the group. In 810, the exact permanent target and its No Undo label are visible before scrolling. Use either count to move within the same list. Searching for only Trash items still keeps confirmation blocked until the permanent target is shown again.

## Verification

46 XCTest cases and 12 Swift Testing cases passed. The native render regression places the sole permanent target at original index 320 and checks that its name and action are above the first Trash row in both appearances. The plan and result search tests cover filtering, pending reads, preserved confirmation scope and completed action summaries.

The two signed packages went through the same foreground fixture in light and dark mode, with each review at 820 × 640 points. Each plan contained 16 Trash targets and one permanent cache path. In 809 the cache path was outside the initial viewport. In 810 it was visible with its action and No Undo text. Tab reached the Trash shortcut and drew the ebb focus indicator in both appearances. The count buttons navigated between the two groups. The Trash-only search blocked confirmation after acknowledgement, and clearing it revealed the permanent target again at the same sheet size. Discard emptied the queue. The operation history stayed empty, and the file and saved-scan fingerprints matched.

Both packages passed strict local signature verification. Seven packaged-helper checks on 810 passed, including exact mixed review and discard, bound scans and a changed-location check. Some synthetic input replays stopped responding to Tab after opening the sheet, and one pointer replay left the review button unactivated. Both appearances have successful keyboard and viewport traces. Reliable physical input, spoken VoiceOver and frame pacing still need dedicated verification.

[Foreground comparison](../../dist/native/Comparisons/809-810/comparison.html) · [Verification data](../../dist/native/Comparisons/809-810/native-checks.json)
