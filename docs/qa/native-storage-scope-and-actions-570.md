# Storage scan scope and first-use actions

Build **0.8.324 / 570** puts the scanned amount and scan time beneath the location name. Disk capacity remains a separate reading on the right, with the usage bar matching the low-space warning. The folder map still shows the file count and the largest items.

**Browse files** has a fixed position while suggestions load or fail. Once suggestions arrive, **Review suggestions** appears beside it and opens Clean up. When a location is unavailable, **Choose a location…** is beside the saved-scan heading and **Browse saved map** opens the recorded result in Rings.

## Foreground first-use checks

The signed 569 and 570 desktop executables ran in isolated bundle copies with separate fresh homes. Both selected the same mounted Studio Archive APFS image through the native folder panel. The image had 6.7% free space and held five generated files. The default-size 570 window showed **409.3 MB scanned**, the scan time and **29.4 MB free on disk at last scan**. Project Archive remained the largest item.

| Journey | Observed result |
| --- | --- |
| Storage → Browse files → Project Archive → Review Copy.mov | The app opened the files list, kept the parent breadcrumb and showed the exact path in file details. |
| Add to cleanup → Review 1 selected | The review named only `Review Copy.mov`, showed its exact path and proposed moving one item to Trash. The planned size was 25.2 MB. Approval remained disabled until acknowledgement. |
| Discard review | Browse returned to Project Archive in List mode and the same file stayed checked. All five file hashes matched and the helper reported zero pending plans and zero operations. |
| Eject the owned image while Storage is visible | The scan header retained its amount and time and showed **Choose a location…**. **Browse saved map** opened Rings with Project Archive visible and live selection unavailable. The persisted scan still had the same bound filesystem identity. |

A second isolated run held the real helper's `/findings` response on loopback while allowing the other reads to finish. **Checking suggestions** and **Browse files** appeared together. Opening Browse reached the same folder's List without releasing the request. On return, releasing the response showed seven suggestions and both actions. **Review suggestions** opened Clean up.

## Layout and package checks

The mounted test uses 1,112 × 704 and 1,292 × 864 workspaces in light and dark. It compares the action position in the ready, pending, empty, failed and saved states, including saved results with suggestions. A long mixed-script location tests the scan scope, disk capacity and recovery controls at minimum width. The primary workspace retains the map and fits without a scroller.

The full Swift run passed 980 XCTest and 308 Swift Testing cases. Seven opt-in XCTest cases were skipped. The isolated layout run also exercises the long-name fixture with the host window explicitly set to each appearance.

The prepared 570 app and helper passed strict signature verification. The helper's bound selection, replacement refusal and fresh-selection recovery passed. The recorded 569 package checksums matched. The full first-use and eject walkthrough used the default-size dark window. A separate light run opened a saved scan, showed both actions, and used Review suggestions to reach Clean up. Mounted renders covered both sizes and appearances.
