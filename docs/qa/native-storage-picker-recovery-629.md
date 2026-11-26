# Scan location recovery, build 629

When the engine reports that a listed location is unavailable, the picker retains its selection and path and shows **Unavailable** in the row and details. **Refresh locations** is available beside that state. The unavailable capture invalidates earlier scan preparation. A successful refresh must be followed by a fresh capture before the picker can admit a scan.

A catalog that omits the selected location clears the selection and explains that the location is no longer listed. An eject remains recorded while the volume is absent, so a later mount event refreshes the picker even after an intervening catalog read. If a replacement occupies the same path, the user must select and verify it before scanning.

The mounted tests check the 740 × 548 point sheet in light and dark appearances. The unavailable folder keeps its identity, the recovery action is visible and the scan footer remains at the same painted position. The state tests cover failed refresh, a fresh capture for the same folder, an absent disk and explicit choice of a replacement.

## Packaged verification

- The signed 629 helper recognizes an owned local folder under a fixture CloudStorage directory. Moving it out produces the explicit unavailable response. Returning it allows capture with the same object identity. The metadata checks create no scan and preserve the payload.
- Two real APFS images were mounted in turn at one owned path. After the first image detached, the fresh catalog omitted the disk and the saved tree response remained identical. The second image appeared with a different identity. The helper refused the old capture, preserved the earlier scan and tree response, and accepted a new scan after a fresh capture. Both fixture payloads kept their bytes. Both images were detached.
- Five independent bound-scan smoke checks passed. Build 629 passed strict deep signature verification. The build 628 executable, helper and metadata match their recorded hashes.
- The full serial run passed 1,055 XCTest and all 325 Swift Testing cases with zero failures. Seven opt-in XCTest cases were skipped. A subsequent focused check verifies that another capture is blocked before refresh even when the service has a successful response ready.

This verifies the local CloudStorage response and real APFS image lifecycle. Live File Provider account transitions, network disconnections and physical devices remain open.
