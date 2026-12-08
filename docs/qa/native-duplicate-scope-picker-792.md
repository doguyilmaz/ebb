# Show the copy scope directly in Compare

Build **0.8.545 /791** puts the copy scopes behind a menu. Build **0.8.546 /792** puts All, In review and Staying, with their counts, directly above the copy list. Changing that scope filters the list while retaining the compared path, keeper and review draft. Excluding a copy updates both counts. The expanded photo and PDF comparison shows the controls when the copy outline opens, while Back to previews remains in its usual toolbar position.

The compact toolbar keeps the copy pager and review checkbox on the same row. The filter-match shortcut uses an icon when space is tight and keeps its full accessible name and help. In review counts the proposed extras for the current match. The separate review action continues to check whether that proposal is ready for approval.

## Verification

- The mounted 32-copy checks covered both appearances and exact scope counts, exclusion, unchanged outline identity and bounds, retained scroll position and preserved comparison. The 952-point layout kept four file rows visible. The 760-point expanded photo check verified the alignment of the scope buttons, toolbar and retained keeper row.
- A foreground isolated native fixture accepted pointer clicks through All, In review, Staying and back to All. The copy outline showed three, two, one and three rows. The same two paths stayed open in Compare. The accessibility tree exposed the selected scope and counts. This exercised the same desktop UI with synthetic paths and no filesystem reads or writes.
- The Duplicates run passed 195 XCTest and three Swift Testing functions. Two opt-in XCTest functions were skipped in that run. One of them then passed separately with the packaged helper, exercising targeted search, PNG/PDF previews, exact-keeper review, Trash and Undo using owned fixture files. The opt-in keeper benchmark was outside this change. The packaged helper also passed seven bound scan, review and duplicate checks. Both comparison bundles passed strict local signature verification.

The mounted and foreground checks verify list behavior and settled geometry. This checkpoint did not measure frame pacing, VoiceOver speech, whole-app CPU or memory.

[Build 792 captures](../../dist/native/Comparisons/791-792/copies.html) · [Finder pair](<../../dist/Compare Apps/05 Önce ve sonra/791-792>)
