# Browse keeps a Contents search with its folder

Build **0.8.468 /714** ties the Contents query to the map that is visible. An unvisited folder opens with its full Contents list. Returning to a recent folder restores its search. While a destination is loading, the previous map and its search remain together.

| Build 713 | Build 714 |
| --- | --- |
| A Contents query followed the user into the next folder. The chart could show files while Contents reported zero matches from the previous query. | The destination loads with its own query. The chart and Contents describe the same folder immediately. |
| The AppKit field kept the same action target through a folder change. | The previous field retires when the new map arrives. The viewport keeps its size and identity. |
| The final breadcrumb was a button that reopened the displayed folder. | The current crumb reads as a location. Earlier folders remain navigation controls. |

**Search file list** carries the current query explicitly into List. Editing Contents leaves an existing file-list query alone. Cleanup selection and chart sorting retain their own state. The recent-folder cache holds up to 24 locations and is cleared when the scan root changes.

To compare the packages, choose a folder visible in Browse → Blocks, filter Contents by that folder’s name, and open it. Return to the parent and verify which query is restored. In the capture fixture the parent query is **Projects**. On arrival, 713 hides both files in Contents behind that query. 714 displays both files. This sequence also checks the old native field and the scroll viewport during the handoff.

## Verification

The same mounted AppKit regression failed on the exact 713 source in both appearances and passed on 714 at 1112 × 704 points. It drove the native text field action, held the parent's map while the child was pending, checked both painted child rows, and invoked the retired field action after the transition. Returning to each folder recovered its query. The scroll viewport retained the exact AppKit view and frame, and the checked path and file-list query stayed intact.

The Browse pass completed 75 XCTest and 11 Swift Testing cases. A second map interaction and handoff pass completed three XCTest and 17 Swift Testing cases, with overlapping coverage. The prepared release passed strict signature verification and all six bound scan and duplicate helper checks. The visual evidence comes from mounted views. Foreground pointer and VoiceOver traversal, physical frame pacing and production resource measurements remain open.
