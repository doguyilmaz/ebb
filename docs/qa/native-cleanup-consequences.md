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

## Inspect a file before confirming

Build **0.8.212 /458** follows the Browse file hierarchy in a review. The name and containing folder are independently readable, and a mixed review puts the recovery effect directly under each action. The result distinguishes a restorable receipt, a Finder Trash location and completed actions without Undo. Details opens in the same sheet, exposes the exact copyable target first and preserves guidance, warnings and command text.

| Before | After | Why |
| --- | --- | --- |
| The name appeared twice in the row and could crowd out the distinguishing folder | A separate name and containing-folder line for ordinary files | Matching filenames can be distinguished by their location. |
| The only recovery guidance lived below the mixed list | Recovery guidance beside each action and relevant outcome | The file and its consequences can be read together. |
| A row opened a separate popover for its evidence | The list and its headings yield the same space to the details pane | Back or Escape returns to the same row and focus without rebuilding the list. |
| The acknowledgment text sat beside a small toggle | The acknowledgment is one native labelled checkbox | Either the text or the checkbox can be clicked. |

Mounted light and dark checks at 820 × 450 and 820 × 640 cover the aligned review, same-name files in different folders, long multilingual targets, long app evidence and the fixed confirmation position. The full Swift run passed 845 XCTest cases and 266 Swift Testing cases, with seven opt-in XCTest skips. Two consecutive Argent replays of a 50-step sequence passed on the isolated native UI, each with 42 non-comment steps. The sequence opened a saved Trash-and-permanent review, verified the exact locations, used both Escape and Back, acknowledged by clicking the label, pressed Return and kept the mixed review open, then used Review later. Accessibility inspection verified that the enabled review action becomes disabled while reading details and is enabled again after returning. The helper reported the same unapproved plan and zero operations after replay. All 20 original fixture files matched their hashes.

The signed 458 helper separately ran a two-item review against generated data. The only affected paths were the selected installer and disposable package cache. The installer was restored via its receipt, and 19 fixture files matched their original hashes. Packaged app inspection, reset, removal and undo also passed. Physical frame pacing, VoiceOver speech and large real-world cleanup inventories remain open.
