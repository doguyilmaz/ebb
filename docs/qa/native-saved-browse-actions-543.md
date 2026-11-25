# Browse after a scan location disconnects

Build **0.8.297 /543** keeps the saved map and file details available when a bound scan location is unavailable. Browse labels the saved result and puts **Choose location** in the same spot as **Review selection**. The checked draft stays visible. File details retain the recorded path and **Copy location**. Finder, new cleanup selections and preparation of a new cleanup review are disabled for the unavailable source. Removing an item from the draft still works.

The action handlers also check the source when a previously opened native menu is used. A cleanup plan received after a confirmed disconnect is discarded before presentation. A directory-level conflict triggers verification of the saved root, since a nested folder can fail while the selected source remains available.

## Verification

- Two foreground runs used isolated release builds 542 and 543 and two owned APFS disk images. List showed the original file, and selecting it enabled the file-detail review. Ejecting the disk left the same detail open and disabled Finder and review. Copy location and removal from the draft were still available. Build 543 reported identical accessibility frames for both detail actions before and after eject.
- List offered the saved map and kept the selected count. The recovery button occupied the same frame as the previous review button. Rings still showed the original file. Its native menu offered Details and Remove from cleanup while the item was checked.
- Attaching a different image to the same mount path kept the earlier scan and selection. The packaged helper refused the old identity. Selecting the location through the Browse chooser produced a new scan identity and displayed the second file with an empty draft.
- The saved metadata and tree hashes matched before and after eject and after the replacement mounted. The authored files retained their bytes. Neither session executed a cleanup. Both test images were detached, and the isolated service stopped when its app quit.
- The mounted regression checks the same map instance, bounds and geometry-build count across the disconnect. The shared footer keeps both mixed-selection counts readable in light and dark mode and holds the action in place across List and Rings.
- The full Swift run passed 957 XCTest cases and 302 Swift Testing cases. Seven opt-in XCTest cases were skipped.
- The prepared package and its isolated QA copy passed strict signature verification. The packaged helper passed its bound capture, rescan, replacement refusal and explicit recovery checks. Build 540's binary, helper and plist matched their earlier hashes.

Physical removable media and network or File Provider disconnections need separate coverage. This pass used macOS unmount notifications and bound-source conflicts. The in-app workflow was recorded in two phases around the host-side APFS operation.
