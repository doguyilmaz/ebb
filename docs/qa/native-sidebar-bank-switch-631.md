# Sidebar bank switching, build 631

Switching between the main navigation and Tools replaces the controls as a group. The sidebar width stays at 88 points. More and Back still transfer keyboard focus when activated from the keyboard. Changing pages from outside the sidebar keeps the workspace field editor and its selected text.

The build 630 capture taken immediately after selecting Maintenance showed Storage, Browse and More still visible over the incoming Tools rail. The same mounted search fixture checks that Maintenance appears with More absent, and that Apps appears with Back absent on the return. The test keeps system motion enabled. It verifies the settled view after each selection and the existing first responder and selection range.

## Other failing measurements from 630

| Control | Direct evidence |
| --- | --- |
| Browse Back | Zero changed pixels in the region covering the label and chevron while the file detail loaded. The regression also covers a long multilingual name, a retained draft, Escape and the original list position. |
| PDF page readout | Zero changed pixels after the largest-change shortcut appeared for the next candidate in light and dark. The readout test compares those pixels at the same coordinates and still checks the candidate label and available space. |
| Mixed cleanup review | The two messages in each column begin on the same painted edge in the dark reference. The test measures text ink, keeps a one-point allowance for different initial letters, and still checks visibility, row spacing and the confirmation position in light and dark. |
| Duplicate keeper | The keeper title and its path have visibly separate lines. The regression checks for a gap of at least two points between their painted text, plus room before the size column and file list. |

All five previously failing cases passed in isolation and in the full run. The full run recorded 1,056 XCTest passes, seven opt-in skips, and 325 Swift Testing passes. The screenshot and pixel checks exercise mounted AppKit windows. Foreground VoiceOver and physical display frame pacing remain open.

The build 631 package passed strict deep signature verification and the five packaged bound-scan smoke checks. The build 630 executable, helper and bundle metadata matched their recorded hashes after packaging.
