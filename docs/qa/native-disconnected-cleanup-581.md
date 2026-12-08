# Keep cleanup reviews tied to their scan location

The native workspace can still show a saved scan when a mounted disk is ejected. The cleanup workspace now marks that information as saved and pauses actions that need the live source. People can read the findings, copy recorded paths, manage notes and keep their earlier selections while choosing where to scan again.

| Before | After | Why |
| --- | --- | --- |
| Build 579 kept the Trash confirmation enabled after an APFS volume was ejected. | A bound review carries the path and identity of its scan. Eject, unavailability or a different identity disables confirmation. | The review remains readable and communicates why its actions must wait. |
| Clean up continued to advertise review, and a second Review action remained in the workspace status bar. | Clean up offers one recovery action. The status bar describes the saved selection, and recorded locations remain available to copy. | The primary control reflects what is possible in that state. |
| The recovery route required leaving the review and finding the location control. | Choose location closes the review before presenting the native picker. Cancel returns to the saved workspace and keeps the selection. | The user can recover without entering another workflow or starting a scan. |

The engine's existing private source checks still gate review preparation, approval and execution. The additional source data is used for display and to stop the desktop from submitting requests it already knows are stale. Independent folder and direct app inspections retain their own sources. Older engines can omit the new field.

## Verification

Build 579 reproduced the enabled confirmation after eject. Builds 580 and 581 disabled the already-acknowledged confirmation and opened the picker on request. Cancel preserved the checked suggestion and the saved findings. In 581 the status bar showed the saved selection and only one location action appeared on Clean up. Reopening the review kept it paused.

The 581 helper explicitly scanned a second APFS image mounted at the same path. The new scan carried the second identity, and attempting to approve the old review returned `scan-location-changed`. The open sheet showed the changed location and confirmation stayed disabled. Discard closed the review. Browse showed only the replacement image's file. The original payload and the replacement file retained their original hashes, and the helper reported zero cleanup operations. The saved scan's hashes matched before the explicit replacement scan.

The full Swift suite passed 991 XCTest cases and 311 Swift Testing cases, with 7 opt-in XCTest cases skipped. The light and dark workspace checks cover the retained selection, stable outline and recovered footer. The Go suite passed across 30 packages, including the generated API schema check. The affected app and server race suites passed. The exact 581 helper passed its bound-scan smoke checks, strict app signature verification passed, and the build 579 hashes matched.

The foreground fixture uses disposable APFS images. Physical removable devices and live cloud-provider disconnects were outside this test.
