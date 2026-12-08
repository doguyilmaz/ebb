# Compare an exact match's recoverable space

Build **0.8.478 /724** shows an estimate beside **Review extra copies** in **Duplicates → Compare**. The line above it gives the logical size of each file. The estimate adds the recorded recoverable space of the extra copies included in that match's review. Changing the keeper or leaving a copy in place updates it on the same screen.

**No estimated savings** identifies a draft that still has copies to review and reports zero recoverable bytes. When the match is skipped or every extra copy stays in place, the estimate disappears and the action reads **No copies to review**. The footer continues to describe all included matches in the displayed search. Files in Trash still use space.

## Compare 723 and 724

The local catalog links both prepared apps and the side-by-side captures. The normal light comparison uses a 952 × 454 pt workspace. The enlarged dark comparison uses 760 × 454 pt. Each pair uses the same mounted AppKit fixture and draft. [Comparison catalog](native-comparison-catalog.md).

In the fixture, the first match has four 8 MB files. Its draft is estimated at 4 MB. Leaving the Delivery copy in place changes the estimate to 1 MB. Keeping the Imports copy changes the estimate to 8 MB. Leaving the old keeper in place leaves one selected copy reporting zero recoverable bytes. Skipping the match clears its estimate. Selecting the next match displays its own 12 MB estimate.

## Verification

The focused selection passed all 59 XCTest cases. The new regression checks the rendered estimate, its alignment with the logical size, and the native copy outline's frame and identity through every change. The 723 baseline failed the new regression because it lacked the estimate.

An earlier candidate increased the comparison header height and failed the existing expanded reference-file test. The 723 source passed that test. The final candidate retains the original 24 pt header measure. The expanded reference-file test and paired heading baseline both pass with that measure.

Strict signature verification passed for the prepared app. Its bundled helper passed six isolated bound-scan and duplicate checks. A separate native store integration run passed folder search, guarded PNG/PDF previews, reviewed Trash and byte-preserving Undo against that helper.

The mounted captures test layout and displayed text. Foreground frame pacing and sustained process CPU and memory are outside this checkpoint's measurements.
