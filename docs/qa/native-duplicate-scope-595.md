# Exact copies review scope

Build **0.8.349 /595** clarifies what the bulk review will contain in both Compare and Groups. The comparison can show one extra copy at a time. The review includes every extra from the included matches and leaves their chosen keepers in place.

| Before | After |
| --- | --- |
| A filtered view with skipped matches showed the number of included matches and estimated size. The number of proposed extra copies was absent from the footer. | The same footer shows how many matches are included and how many extra copies enter review. The space estimate has a distinct, labelled position beside the action. |
| The skipped-match note displaced the explanation of how the filter affects review. | The footer shows both the skipped count and the full extra-copy scope together. |

The projection counts extra copies while preparing the existing filtered result. Keeper changes update the estimate using the existing projection and preserve the copy count. The count follows the recorded search result. The helper checks the selected paths when preparing the review.

## Verification

- In the mounted 1,000-point workspace, the filter found one name in each of two matches. One match was skipped. Compare and Groups each rendered two extra copies for review. Changing the keeper changed the estimate from 5 MB to 4 MB and kept the action in the same position. Light and dark appearance passed. The 594 comparison was rendered with the same fixture.
- The targeted run passed 181 XCTest cases and three Swift Testing cases. The three opt-in XCTest cases ran separately with build 595’s packaged helper and passed. The complete Swift Testing run passed all 317 cases in 64 suites.
- In an isolated folder, the helper proposed the exact extra PDF, whose name did not match the filter, and recorded the selected original PDF as the keeper. The skipped image match remained out of the plan. Discard, the full follow-up review, guarded previews, Trash and byte-for-byte Undo passed. Similar images and Similar PDFs also passed with the packaged helper and mounted native workspaces. The tests operated on disposable files.
- Build 595 passed strict recursive signature verification and the bound scan smoke test. Build 594’s executable, bundled helper and Info.plist hashes matched. Foreground transition timing remains a separate check.
