# Native popover focus and app identity

November 24, 2026. The popover focus reset cleared the AppKit field editor and its selection after a user chose a responder. The regression reproduced with both orders of the show and key-window notifications. The shared reset was removed from 14 surfaces. AppKit and SwiftUI now establish and retain focus, including the existing per-control focus indication.

Left behind collapsed a two-line title to one line and an ellipsis at 569 points wide. The installed, live and left-behind profiles now reserve the same 82-point identity height. Both title lines, the version and the actions paint in order at 569 or 610 points in light and dark appearance. The 610 × 540 point installed panel keeps four complete file rows and a visible Review removal button in the footer.

[Left behind at 569 points](images/popover-focus-app-identity/left-behind-light.png) and [installed at 610 × 540 points](images/popover-focus-app-identity/installed-narrow-dark.png).

The focus regression uses a hosted Quick Actions panel, a native field editor and deterministic AppKit notifications. The placement check opens a real popover on both the screen edge and an inset window. VoiceOver, Full Keyboard Access and the system Reduce Motion setting require separate foreground acceptance.

The Space Flows fade follow-up in 436 already recalculates after document layout and anchor restoration. The current suite retains coverage for a graph changing between fitting and overflowing at a fixed scroll offset.

Forty-six focused checks passed, including both on-screen popover placements. The signed comparison app is `dist/native/Prepared/0.8.191-437/ebb.app`. Its exact helper passed the isolated native smoke suite, including explicit review, Trash, byte-for-byte Undo and concurrent launch ownership. The 436 application executable, helper and Info.plist checksums still match.

The smoke run used the unmodified `TMPDIR` path from the normal script. An earlier wrapper resolved that spelling before passing it to the helper and then hit the scan-root boundary on the child query. The alternate absolute spelling remains outside this pass.

In the isolated 437 window, both the short and long installed app names retained the same action line, file filter and footer. Quick Actions opened with Search focused, switched groups on pointer input, traversed to the selected group with Tab and dismissed with Escape. An earlier Tab after background launch dismissed the popover, so that launch path has no stable traversal result yet. Both fixture bundles retained all six file checksums, and the app and helper exited.

The full Swift suite passed with 832 XCTest cases, six skips and 254 Swift Testing cases.
