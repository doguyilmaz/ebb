# Recover the saved source after a scan failure

Build **0.8.355 /601** keeps **Browse files** and the ordinary cleanup review entry point available when a scan of a different location fails. Storage shows the saved result and offers location choice. Scan details identifies the failed target.

When a bound scan fails at the saved location, the native store keeps the snapshot and checked paths while it blocks live file actions. The scan-status path triggers an identity check because a status can name the same path after a different selection failed there. Storage offers **Check connection** for an unavailable or disconnected source. A matching identity clears the warning and reloads live directory contents. A confirmed replacement requires a fresh selection.

## Verification

- 45 focused XCTest cases and 33 Swift Testing cases passed. The native layout checks cover both appearances at the narrow workspace width with a long mixed-script disk name. In the other-location case, Browse stays available and the main layout anchors keep their positions.
- The full serial Swift run passed 1,019 XCTest cases and 319 Swift Testing cases, with seven environment-dependent XCTest skips. Focused Go checks passed for bound scan and root identity in the app and server packages.
- The signed helper distinguished an absent folder, its original return, a replacement at the same path, and explicit reselection. The connection check left the saved scan unchanged.
- An isolated helper with two APFS images captured and scanned a subfolder, rejected access after eject, and refused the second image at the same mount path. Reattaching the original image restored its live directory listing without rescanning. The saved snapshot and both files retained their contents. This was an engine-level check with mounted images. Physical-device, network and live provider tests remain open.
- The 601 bundle passed strict signature verification. The 600 desktop, helper and Info.plist hashes matched their pre-build values.

After the tests completed and both images were detached, the inactive scratch, owned fixtures and temporary renders were removed. They occupied 1,829,044,224 allocated bytes.
