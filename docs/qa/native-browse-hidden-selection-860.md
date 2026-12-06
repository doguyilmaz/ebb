# Review checked paths outside the current Browse list

Build **0.8.614 / 860** makes the scope of a Browse cleanup draft visible in List and Large files.

| Before | After | Why |
| --- | --- | --- |
| List showed only the total checked in Browse. A file checked in another folder was visible in the proposed review. | The footer shows how many checked paths are outside the current results. | The review can include files excluded by navigation, search or result limits. |
| Inspecting the proposed action was the first way to see the exact earlier location from the current list. | The footer opens a compact view of the exact checked paths, with individual **Uncheck** actions and **Copy location**. | The user can distinguish files with the same name and adjust the draft without leaving Browse. |
| The same global draft traveled between Browse modes. | The existing Review selection button stays beside the result table at the same position. | The new control clarifies the draft before the review. |

The count uses the full returned result after filtering, including rows below the current scroll position. It describes verified List and Large files results. Charts show the total Browse selection. Unchecking removes the exact stored path from the draft. The normal review includes the remaining selected Browse paths and selected cleanup suggestions.

## Verification

- Six focused Swift tests passed. Mounted Browse checks verify the footer in light and dark at minimum and default content widths and keep the table and review button in place. The mounted popover checks same-name and long paths, action bounds and the retained frame after the last item is removed. It uses a scrollable, searchable list for larger drafts.
- The signed 859 baseline selected an Archive report, went back up, then checked a same-named Current report. Its prepared review contained both paths. Signed 860 replays opened the Archive location, unchecked it and prepared only the Current path in List and Large files. Both discarded the review with no operations and verified the three payloads and saved scan fingerprints.
- The first signed capture showed a popover below the parent window and a system-blue focus ring on Done at opening. The corrected popover opens above its trigger, within the frame at 1380 and 1200 points, and uses the app keyboard focus treatment. Accessibility measures preserve the parent window and Review selection button frames through opening, unchecking and dismissal.
- A separate signed minimum-width replay used Tab to focus the Archive report's **Uncheck** action. The captured window shows the app's keyboard focus outline.
- XCTest execution took 11.2 seconds on the final focused run. Preparing the corrected app with the same release cache took 121.6 seconds including the 115.6-second Swift compile. Strict local signature verification passed.

Spoken VoiceOver and physical frame pacing remain open.

[Default-width List](../../dist/native/Comparisons/859-860/list-popover.png) · [Minimum-width Large files](../../dist/native/Comparisons/859-860/large-popover.png) · [Keyboard focus](../../dist/native/Comparisons/859-860/keyboard.png) · [Replay output](../../dist/native/Comparisons/859-860/replay.log)
