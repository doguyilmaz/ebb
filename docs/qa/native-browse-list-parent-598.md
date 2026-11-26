# Return to a folder’s place in Browse List

| Before | After |
| --- | --- |
| Returning to the parent restored its saved scroll offset and cleared the focused row. The folder the user came from could remain offscreen. | List highlights the exact departed folder and uses the smallest scroll adjustment needed to show it. An already visible row keeps the saved viewport. |

The destination must be the immediate parent within the same scan and connection. The folder must appear in the returned list. The highlight stays separate from the cleanup draft. Return from the highlighted row in the focused table opens that folder again.

## Verification

- The mounted Browse workspace opened a child, returned to a parent with 71 rows and reopened the exact highlighted folder using the native table’s Return handler. The table object and cleanup draft were retained throughout.
- The mounted table check exercises a parent refresh before layout. It verifies minimum scrolling, an exact Return target and no inherited highlight after the scan is replaced.
- The Browse run passed 84 XCTest cases and 14 Swift Testing cases. An additional 39 XCTest cases passed on the shared native scroller. All 317 Swift Testing cases passed in the full run.
- Build **0.8.352 /598** passed strict recursive signature verification. Bound scanning and the native selected-folder integration passed against its exact bundled helper, including byte-for-byte Undo with owned fixtures. Build 597’s executable, helper and Info.plist hashes matched. Foreground gesture timing was outside this verification.
