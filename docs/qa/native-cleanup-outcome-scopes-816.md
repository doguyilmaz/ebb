# Find the exact files behind a cleanup result

Build **0.8.570 / 816** turns the result counts into filters in the shared cleanup and app review sheet. Select **In Trash**, **Kept** or one of the other recorded outcomes to see only its rows. **All results** clears the outcome filter and keeps the entered file or location search. The counts continue to describe the full operation. Receipt or history warnings remain discoverable under **Needs attention**.

The outcome model follows the operation receipts. A failed Trash action that removed some contents is **Partial**. A refused action and a processed manual entry count as **Kept**. Paths after a stopped operation retain their original indices and appear under **Unprocessed**. The filters index the received results once and reuse the outcome indices for both ordinary and cancellable searches. The duplicate review retains its Results and Left out of cleanup controls and reuses the stored totals.

The result footer drops the empty approval slot after the action completes. The sheet stays the same size, with the extra 48 points given to the list. Confirmation still has its acknowledgement slot during review.

## Signed walkthrough

The 814 and 816 applications ran with isolated helpers and the same 14-file Trash review. The fixture changed one of two same-named files after preparing the plan. Each helper moved the 13 reviewed, unchanged files to the owned Trash and recorded the edited file as kept. An unselected neighbor stayed untouched. All 13 moves were then restored and all fixture digests and modification times matched.

In 816 the native search found both copies of `Master.mov`. **Kept** showed only the South path, **In Trash** only the North path. **All results** returned both hits with the search still active. The counts, sheet size and sheet position stayed stable. The 816 replay ran in both appearances. The 814 package provided the light control without the direct outcome controls.

Mounted assertions cover all six outcomes at the sheet width with five-digit counts in each appearance, exact outcome grouping of partially emptied Trash, warnings, manual entries and unprocessed paths, and unchanged execution requests during search.

The full run reported 1,245 XCTest cases with eight conditional skips and zero failures. All 373 Swift Testing cases passed. The 816 helper passed seven bound scan, duplicate and review checks. The separately enabled duplicate store integration passed exact-keeper review, guarded PNG/PDF previews and byte-exact Trash and Undo. Physical display pacing and spoken VoiceOver have separate verification.

[Before and after](../../dist/native/Comparisons/814-816/comparison.html) · [Signed evidence](../../dist/native/Comparisons/814-816/foreground.json) · [Swift verification](../../dist/native/Comparisons/814-816/swift-verification.txt) · [Packaged helper](../../dist/native/Comparisons/814-816/helper-checks.txt) · [Duplicate store](../../dist/native/Comparisons/814-816/duplicate-store.json)
