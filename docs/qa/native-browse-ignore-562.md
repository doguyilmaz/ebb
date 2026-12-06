# Keep an open Browse detail current after an ignore change

Build **0.8.316 / 562** updates the consequence and ignore action in the open file detail when the helper saves the change. The finding disclosure stays open. A separately checked file remains in the manual cleanup draft, and the review button waits for current file details.

| Before | After | Why |
| --- | --- | --- |
| While the next explanation was held, the action could read **Stop ignoring** and the same finding could still say **Delete permanently**. | The saved annotation updates the finding used by the action, explanation and location list together. | The panel describes the action the user has just taken. |
| A failed refresh replaced the visible detail with an error view. | The last detail remains visible with a retry in the header. Review waits for current details, and the file's Finder button is disabled in the failed state. | The user keeps the same file context and can retry the read from that context. |

The write and its acknowledgement are tied to the connection, scan and path that supplied the finding. A saved result retires older detail reads. The new read still uses the helper's current protection and finding data.

## Verification

The 561 fixture opened the production Browse file sheet and expanded its only finding. An owned response gate held the next file explanation after the helper saved Ignore. The action had already changed to **Stop ignoring**, while the earlier deletion heading remained in the tree.

The 562 test hosted the same production detail view in a compact AppKit window so the controls could be driven independently of the workspace sheet. With the corresponding explanation held, the finding already read **Ignored in cleanup**. The manually selected file retained **Remove from cleanup**, and **Review 1 selected** was disabled while the details were stale. A controlled failure exposed **Retry details** and retained the acknowledged finding. Retry recovered the read. **Stop ignoring** restored the original proposed action and the explicit path was then unchecked. The ordinary 22-step flow passed twice. The disclosure click used its leading edge from the accessibility frame, followed by scrolling within the compact document area.

The state regressions verify that a late pre-write response cannot overwrite the saved annotation, a failed refresh preserves the file and confirmed finding, and cancelling a detail retires its annotation ownership. A gated write and dependent read verify that the acknowledgement arrives between them. An old connection completing the write leaves the replacement connection's state alone.

The fixture's saved scan and payload hash matched at shutdown. The ignore setting was restored and both queues were empty. The full Swift suite passed 972 XCTest and 307 Swift Testing cases, with seven opt-in XCTest skips. The 562 bundle passed strict signature verification, and its exact helper passed bound-source recovery and the native integration suite. The recorded 561 desktop binary, helper and Info.plist hashes matched.
