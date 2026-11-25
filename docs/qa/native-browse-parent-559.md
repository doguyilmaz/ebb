# Return to a folder's parent in Browse

Build **0.8.313 / 559** restores your place when you press ⌘↑ with the map focused. The folder you came from is highlighted on the map and in Contents. Its size and share appear in the footer. Press Return to reopen it. Cleanup selections are independent of this highlight.

| Before | After | Why |
| --- | --- | --- |
| Going up dropped the current branch from the map and Contents. | The parent opens with the departed folder highlighted. | You can see how the folder fits among its siblings and reopen it with the keyboard. |
| The footer added a generic Parent link when moving off the root. | A fixed slot identifies the scan root or names the parent destination. | The readout keeps its width and the shortcut has a visible destination. |
| Nested parent fills were close to the panel color in Blocks and Columns. | Branch identity is more visible on parent surfaces, with stronger tint on the terminal areas. | You can trace a branch across levels while still seeing the containment. |

## Columns comparison

Both captures show the same Projects folder immediately after ⌘↑ from Client Work.

| 558 | 559 |
| --- | --- |
| ![Build 558 with no branch highlighted](native-browse-parent-before-559.png) | ![Build 559 with Client Work highlighted in Columns and Contents](native-browse-parent-559.png) |

## Native verification

The initial tests reproduced the lost focus in all three maps and the changing footer width in the previous code. The updated checks exercise the exact Return action after reentering the parent, the linked readout, and the absence of an opacity animation on the keyboard path. Mounted layout checks cover a scan root, a short name and a long Unicode name in light and dark. Existing tests check label contrast, branch colors across chart weights and retired map actions.

The isolated foreground AppKit fixture mounted the production Browse workspace and read a saved, bound scan of 32 files. In Rings, Blocks and Columns, ⌘↑ from Client Work opened Projects and displayed Client Work's size and share. Its cleanup checkbox stayed clear. Return reopened Client Work in the same chart mode. All 32 file hashes matched at fixture shutdown. The foreground runs cover the standard pane and keyboard. Build 560 covers [expanded-pane keyboard focus](native-browse-expansion-560.md). Trackpad frame pacing and spoken VoiceOver output remain open.

The full Swift run passed 967 XCTest cases and 306 Swift Testing cases. Seven opt-in XCTest cases were skipped. The prepared 559 app passed strict signature verification, and the recorded hashes of the 558 desktop executable, helper and Info.plist matched. The exact packaged 559 helper passed the bound scan and explicit source recovery smoke test, plus the native integration suite covering review, Trash and Undo on owned files.
