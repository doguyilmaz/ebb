# Navigate cleanup review outcomes

Build **0.8.294 /540** groups the proposed items by their outcome inside the shared cleanup review. The summary buttons go directly to the matching section. Every item remains in the same list, and the confirmation label includes the number of actions it will run. The helper executes the original plan in its recorded order.

| Before | After | Why |
| --- | --- | --- |
| The summary counted the action types. Finding a specific item in a long review required scrolling. | The counts for Trash, permanent deletion, cleanup tools, other actions and kept items are section controls when the review has multiple outcomes. | People can go straight to the outcome they want to check. |
| A mixed review used “Run reviewed actions” as its primary label. | The button states the runnable count, such as “Run 13 actions”. Rows that stay in place have their own section. | The full confirmation scope remains legible after navigating to a single section. |

## Layout and interaction

The native mounted review renders all five action labels and the size field at 820 points in light and dark appearance. Same-named targets retain distinguishing folders, their action and their recovery explanation. The mixed two-item sheet grows to 616 points to account for the two group headings. The focused run passed 26 XCTest and seven Swift Testing cases. The grouping test checks that every source index appears in its expected outcome and that the index order is preserved inside each section.

## Foreground macOS walkthrough

The isolated QA copy used the release-compiled desktop objects and the packaged 540 helper. The signed helper reported exactly 12 Trash items, one permanent deletion and one kept location for the owned scan. It excluded the unrelated file. The review required approval and the confirmation stayed disabled throughout the walkthrough.

| Step | Observed result |
| --- | --- |
| Open the 14-item review from Clean up. | The first Trash item is visible and the confirmation shows the 13 runnable actions. |
| Choose Permanent deletion. | The list scrolls to Transient Preview. Details shows its exact path and “No Undo in ebb”. The underlying confirmation is absent during inspection. |
| Press Escape. | Focus returns to the same Details button and the scrollbar returns to the same value. |
| Choose To Trash, then Kept. | The first Trash row and the protected Studio Originals folder are reachable directly. The reason for keeping the folder is visible. The confirmation count remains 13. |
| Discard. | The review closes and all three original suggestions remain checked. The fixture returns to Storage after clearing the selection. |

All 15 payload hashes and the saved scan identity matched after discard. The helper reported zero active reviews and zero operations. Spoken VoiceOver and physical frame pacing remain open.

The Argent macOS recording `qa-review-actions-540` passed two consecutive 47-step runs, each with ten destination readiness checks. The runner flagged local pixel changes after scrolling and on one detail entry. Five separate captures after a confirmed jump measured the first two differences within the scrollbar's 4 × 49 pixel region of the 1,380 × 900 window. The next two pairs matched pixel for pixel. Every navigation also checks the exact destination row or control.

The full Swift run passed 954 XCTest and 301 Swift Testing cases, with seven opt-in cases skipped. The selected-folder integration passed separately with 540's packaged helper, including guarded previews, exact keeper review, Trash and Undo on owned files. The prepared package and QA copy passed strict signature verification. Build 539's executable, helper and Info.plist hashes matched.
