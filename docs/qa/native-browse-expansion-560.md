# Keyboard focus in expanded Browse maps

Build **0.8.314 / 560** gives the enlarged map keyboard focus as soon as its drawing is ready. Arrow keys highlight an item immediately. Escape restores the normal panel and keeps the current folder and the highlighted item when it exists at the regular size. Return continues from that item.

| Before | After | Why |
| --- | --- | --- |
| After expansion, arrow keys left the readout at its pointer instructions. | The expanded AppKit map receives keyboard input as its layout becomes ready. | You can inspect or navigate immediately after enlarging the map. |
| Closing the expanded map released its highlighted branch. | The normal map adopts the outgoing highlight and publishes it to Contents. | The same branch remains identifiable when the regular layout returns. |

The focus request is tied to the workspace, folder and scan revision. It is consumed after the receiving map can accept keyboard input. The outgoing highlight is taken before the expansion change is published, while its existing registration is still valid. The focus transfer leaves cleanup selections independent.

## Verification

Mounted AppKit checks reproduced the missing first responder and lost highlight in 559. The regression test changes the highlighted branch in the enlarged map and retires the outgoing hover registration at pane publication. It checks the incoming highlight, first responder, cached geometry and cleanup draft. The previously mounted map rejects retired accessibility actions while the expanded panel is open.

The foreground fixture used the production workspace views and a signed helper serving a saved scan of 24 owned files. Starting in Client Work, the flow expands the map, highlights an item with the arrow keys and goes up to Projects with ⌘↑. Escape returns to the regular panel with Client Work and its share still visible. Return reopens Client Work. Argent passed the 18-step Columns flow twice and the same journey in Blocks and Rings. Rings adds a center readout, so its footer check matches the share text to distinguish the two.

All 24 fixture hashes matched at shutdown. The Swift suite passed 968 XCTest and 306 Swift Testing cases, with seven opt-in XCTest skips. The final focus regression and retired-action checks also passed in a targeted rerun. The 560 bundle passed strict signature verification. Its exact helper passed bound scan recovery and the native integration suite, including review, Trash and Undo on owned files. The 559 desktop binary, helper and Info.plist matched their recorded hashes.

Trackpad frame pacing and spoken VoiceOver behavior remain open.
