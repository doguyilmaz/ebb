# App file details in the workspace

Build **0.8.285 /531** opens the association for a specific file inside the Apps detail pane. The same route serves the live library, the disk-scan library and Left behind. The file name, review status and location have their own space. The header action copies the full recorded path. The association comes before the removal effect. Kept files retain their reason and earlier evidence carries a read-only label.

The list stays mounted with the current draft, highlighted row and scroll position. Its actions and accessibility tree are suspended while file details are open. **App files** and Escape return to the list. On an outline row, Command-I opens its details. A keyboard open starts at the Back control. Option-Command-C copies the recorded path while details are open. A replacement inventory retires details from the previous check, including a match at the same path.

## Verification

| Live macOS action | Observed result |
| --- | --- |
| Open the UUID container with the pointer | The file path, recorded identifier, association and removal effect were visible together. **Copy location** stayed unfocused and the underlying outline was absent from the accessibility tree. |
| Highlight that file and press Command-I | The same details opened with focus on **App files**. |
| Press Escape, then Command-I with no pointer action | Focus returned to the outline and the same file reopened. The draft stayed at two checked items. |
| Follow **App files** back and open the shared container | The pane showed **Kept on your Mac** and **Why it stays**. The draft retained its original two items on return. |

The isolated Argent journey `qa-app-file-evidence-531` passed two consecutive replays with 53 checks and actions each. The reviewable path and kept path were stable fixture targets. Small pixel changes were reported immediately after returning to the outline. Its geometry and retained scroll position pass the mounted regression, and the following live checks confirmed the restored count. The replay did not measure physical frame cadence. All seven fixture hashes matched. The helper had no full scan, review or removal operation.

Tab and Option-Tab moved from the programmatically focused Back action to the app library menu in this tool-driven session. The copy button was visible in the accessibility tree. Tab order under Full Keyboard Access and VoiceOver remains open. The copy method retained the exact-path unit test with an isolated pasteboard. The live journey left the system clipboard alone. [Apple's SwiftUI focus guidance](https://developer.apple.com/videos/play/wwdc2023/10162).

The full native suite passed 1,243 tests with seven fixture-dependent skips. The packaged helper separately passed the owned inspection, review, reset, Trash and Undo smoke suite. Strict deep signature verification passed. Build 529's app executable, helper and Info.plist retained their recorded hashes.
