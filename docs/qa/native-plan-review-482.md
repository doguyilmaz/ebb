# The shared file review

Build **0.8.236 /482** carries the first-scan and Browse panel into the confirmation sheet shared by Cleanup, Apps, Duplicates and pending file reviews. The summary shows counts for the exact actions on the left and the item size on the right. The thin strip shows the distribution by item count. Tide marks routine actions, amber marks actions needing attention, and grey marks items kept. Exact categories and counts stay in text for both appearances and accessibility.

The earlier app-data heading put the full application name first. With a long name, the fact that the app stays installed was at the end of the first line, after the name, in both baseline renders. The confirmed app-data effect now gets its own first line, with the application name below it and the full name available in help and the item's Details. Mixed or missing application context uses the general review explanation.

The action rows retain their targets, recorded locations, relationship notes, consequences and Details. The confirmation area retains recovery wording alongside the actual action. The size in the summary is still the reported size of the planned or completed items. A move to Trash leaves the item's space occupied until Trash is emptied.

## Mounted verification

- The long application name combines Latin and Japanese characters. The test renders the actual view in both appearances and checks that the retained-app consequence appears on a line above the app name. It passed within the existing 820 × 450 sheet.
- The mixed case uses matching filenames in different folders, with Trash, permanent deletion, tool-managed, kept and other outcomes. The action counts align and stay above the file heading. The folder, action and recovery labels remain visible.
- The two-file app-data fixture with different recorded relationships fits without list scrolling in both appearances. A same-size footer check exercises the action and recovery labels for Trash, permanent deletion, empty Trash and tool-managed cleanup.
- Focused verification passed 16 XCTest cases and seven review-lifecycle Swift Testing cases. The latter cover approval-only mode, preserving selections, discard, and incomplete outcomes.

## Packaged and foreground verification

- The full Swift suite passed 893 XCTest cases with seven opt-in skips and 277 Swift Testing cases. The exact helper inside 482 passed the native integration suite in a separate fixture, including Trash and byte-for-byte undo.
- A foreground window used the final app in an isolated home with a separate app identity. Storage opened Clean up. The mixed review showed the installed-disk-image path and the cache path, one Trash action and one permanent deletion, and a disabled confirmation. Opening the installer's Details and pressing Escape restored focus to its Details button. Discard preserved the two selections.
- Apps opened Sketchpad. Reset app showed the effect above its name and listed its two recorded data locations. The app bundle was outside the reset review. Discard returned to the same app and its three-item removal selection. No cleanup was executed in either foreground flow.
- All 20 input fingerprints matched after the foreground tests. The restarted isolated helper reported zero reviews, pending plans and operations. Both app signatures verified, and build 481's version metadata, Swift executable and helper hashes matched. Whole-app frame pacing and VoiceOver speech remain open.
