# Keep the location picker usable after eject

Build **0.8.278 /524** watches for completed macOS volume unmounts while the scan location picker is open. A listed disk and its folder candidates remain visible and show **Disconnected**. Their scan action turns off and the sheet keeps its bounds. Unrelated locations remain available.

An in-flight selection capture is retired on eject. A catalog response started before eject also retains the disconnected state when it arrives. Refreshing obtains current observations. A replacement volume at the same path requires a new selection and capture. The bound scan still verifies identity at admission.

## Verification

- The live macOS test used two APFS images with the same mount path and distinct identities. Opening the selector and choosing the first image enabled **Scan location**. Detaching it preserved the selected row and path, exposed **Disconnected** in the detail and disabled the action. The unrelated local MEGA-named fixture remained selectable with its existing cleanup protection message.
- Attaching the second image preserved the previously saved scan. The stale first selection stayed disabled. Refresh showed the replacement row unselected and asked for a new choice. Choosing it enabled scan and the result published the replacement identity and its exact fixture file. The earlier folder, optional cloud-convention folder, and both image fixtures retained their original bytes. Review and cleanup histories stayed empty.
- The focused Swift run passed 47 tests. The regressions cover mounted root and nested folder captures, a path-prefix lookalike, a delayed catalog response and the retained disconnected sheet at 740 × 548 points in both appearances. The signed helper passed the separate capture, replacement refusal, saved-scan retention and recovery smoke. Build 524 passed strict deep signature verification and build 523's prior hashes matched.
- The full Swift suite passed 1,238 tests with 7 fixture-dependent skips.
- With the same packaged helper, an ExFAT image supported root and subfolder capture. Its bound scan returned the exact fixture through the size-filtered file list.
- On a FAT32 image, root and subfolder capture succeeded and the bound scan published the expected identity. The item detail reported zero allocated bytes for a 2,170,000-byte fixture whose filesystem stat reported 4,239 allocated 512-byte blocks. The size-filtered file list omitted it. The fixture content was unchanged and operation history stayed empty. FAT32 allocation reporting needs a separate fix and verification.

This exercise uses real APFS image mounts and a local conventional cloud folder. Physical removal, network outages and live File Provider account transitions remain open.
