# Cleanup review and results

Build **0.8.197 /443** gives each type of action its own count. The review lists what moves to Trash, what is permanently removed, what runs through a tool, and what stays. The file name, location, action and size have consistent positions. After execution the column changes to Outcome in the same space. Completed item sizes are labelled as such because moving a file to Trash may leave it on disk.

| Before | After | Why |
| --- | --- | --- |
| One item count for a mixed cleanup, with the action embedded in the row’s text | Consequence counts and a dedicated Action column | A person can compare actions before approving them. |
| One amount for all completed actions | Completed item size and a separate count for items in Trash | The receipt distinguishes file sizes from capacity and shows which outcome occurred. |
| An acknowledgment slot for every review | A reserved slot for reviews that require acknowledgment | Short reviews give the available space back to the file list. |

[Mixed review in dark appearance](images/cleanup443-mixed-dark.png).

The full Swift suite executed 845 XCTest cases with seven optional skips and zero failures, plus 257 passing Swift Testing cases. Mounted checks cover both appearances, all five summary columns, alignment, an empty review, long paths, two complete rows in a short review and the fixed action footer. Result tests distinguish a completed Trash operation from a refused one and account for legacy responses without receipts.

In an isolated native window using the current Swift source and the 442 helper, a first scan led from Storage to Cleanup. Selecting a demo installer and an old project produced two checked rows. The review showed one Trash action and one permanent deletion. Details exposed the full location. Escape closed Details and Review later saved the review, returning to the same selections. All 20 original fixture inputs matched their hashes. This foreground check covered the path to confirmation. The fixture was closed and removed after verification.

The 443 comparison app passed strict signature verification. The exact bundled helper passed the native integration smoke, including the approval boundary, retained receipts and byte-for-byte Undo in an owned demo directory. The previous bundle’s app executable, helper and version metadata matched their pre-build hashes.

Physical frame pacing, VoiceOver speech and the rest of the product redesign remain open. The next Cleanup selection regression to cover is a context menu opened against rows or checked items that change before the menu action runs.
