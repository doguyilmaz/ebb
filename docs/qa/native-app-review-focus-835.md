# App file choices and review focus

Build **0.8.589 / 835** opens **Choose files** inward from the attached native button. A mouse click shows the checked preset without drawing a blue focus ring. Tab moves through the presets and uses the workspace’s focus treatment. The removal review’s copy-location button uses the same keyboard-sensitive treatment, with the exact path still available.

The earlier 834 default already reviews only the selected app. This follow-up retains the one-path default and the explicitly selected broader scope. [Initial scope and decision flow](native-app-removal-default-834.md).

## Verification

The 834 mouse replays expanded the combined window and popover capture from 1200 × 792 to 1280 × 792 in light appearance and from 1380 × 900 to 1459 × 900 in dark appearance. With 835, opening the popover retains the 1200 × 792 and 1380 × 900 capture dimensions. The pointer captures show the selected row and no blue ring on either first control. One Tab puts Accessibility focus on **App and routine data** and draws the green border on that row in both appearances.

The signed 835 app previews exactly the app bundle, then the bundle with two data locations after an explicit choice, and the same three after rechecking. Each review requires approval. The other installation's preference file stays kept. There were zero recorded file operations and the test files' bytes, inode and modification times all matched after closing the windows. The packaged helper passed 17 checks, including exact Trash and Undo on owned fixtures.

The broader regression run passed 99 XCTest and 22 Swift Testing cases. With keyboard event forwarding added, the filter, selection, detail and review presentation rerun passed all 39 focused tests.

The focus replay covers macOS 26.7.1 at both workspace sizes. The native focus effect on macOS 12–13 and spoken VoiceOver navigation were outside this run. [Light and dark comparison](../../dist/native/Comparisons/834-835/comparison.html) · [Replay results](../../dist/native/Comparisons/834-835/verification.json)
