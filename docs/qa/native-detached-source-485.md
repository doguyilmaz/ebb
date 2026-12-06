# A detached scan stays readable

Build **0.8.239 /485** keeps the saved view of a selected disk or folder independent of live access. The file list, small-file details and optional live children open relative to the verified scan-root descriptor. The root is checked at the end of each read, including a small-file read that finds an item and stops early. If the location has changed, the engine returns a typed conflict before sending live rows. The saved map, stored-children list and stored file details remain available. Browse gives the user a choice to open the saved map or select a location again within the same workspace.

Ordinary cleanup reviews from an identity-bound scan retain that source. Preparation, approval and execution check it. A rescan of the same selected filesystem keeps the review's source identity, with the existing file checks still required. After the source changes, a new scan and review are required. Independent Apps and folder-duplicate reviews keep their own source checks.

A running batch checks the selected location before the next item. If that check fails, the completed receipts remain available and unprocessed items stay identified as such. The engine keeps the saved scan if it can no longer verify its root for the post-cleanup refresh.

## Regression checks

- The baseline replaced an owned selected folder at the same path. It combined old stored data with the replacement's new small file and resolved that small file's details. It also prepared and approved an ordinary review against the detached source. Execution's per-file check refused the missing target, but recorded an attempted cleanup.
- The corrected flow rejects those live reads and review requests. The saved scan is still readable and no operation record is written. An early visitor exit is rejected if the root changed during the read. The mid-batch regression retains one completed Trash receipt and leaves the original second file and its replacement untouched. It also verifies that a fresh scan of the original source preserves the binding.
- All 30 Go packages passed. The app, cleanup, walk and server race suites and `go vet ./...` passed. Scoped Swift verification passed with 32 XCTest and seven Swift Testing cases. The mounted Browse regression checks that the recovery controls fit and the workspace retains its previous bounds and saved scan.
- The full Swift suites passed with 898 XCTest cases counted, seven opt-in skips and 277 Swift Testing cases.

## Packaged and foreground checks

- The signed helper scanned a temporary APFS disk image, then the image was detached and replaced at the same mount path with a second APFS image. Live folder and small-file reads and the ordinary plan, approval and execution routes returned `scan-location-changed`. The saved tree and stored details remained readable, the three saved-state fingerprints matched, and no operation was recorded.
- A fresh choice and bound scan opened the second image and its exact files. The old review was still refused and could be discarded. A new review identified only the new source's target. Reattaching the first image in a different owned location verified both original files. All four authored files in the two images were unchanged and both images were detached.
- The foreground app opened the second image's saved scan while it was detached. Browse List showed both recovery actions. Choose location opened the native picker and Cancel returned to the same folder. View saved map brought back the exact saved file, while attempting to prepare its review produced the source-change notice. No operation was recorded and all three saved-state fingerprints still matched.
- The exact packaged helper passed the native integration sweep, including separate fixture Trash and byte-for-byte undo. Both app signatures verified and build 484's metadata and executable hashes matched.

These checks use macOS APFS disk images and identity-bound snapshots. Physical removable disks, live File Provider behavior and per-file races during an already started operation still require separate verification. The saved view is the last recorded scan after detachment.
