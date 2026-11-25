# Native bound source selection

November 16, 2026. Sources `9d86f69` and `454d5df`. This advances workstream 6; all seven parent workstreams in [the remaining-work index](../NATIVE-REMAINING.md) remain open or partial.

## Spotlight and Connections

Build **0.8.220 /466** uses the native mounted-disk inventory for both shortcuts. The local-token route reads mounts without visiting CloudStorage or conventional provider folders. For a verified local disk, filesystem type, capacity and free space come from the descriptor used to observe the scan identity. A shortcut keeps that identity and its originating service through activation. It sends one bound scan request. It asks for a new selection if its connection has changed. Older-service, network and unverified rows lead to the location chooser.

Spotlight retains the disk command that was presented before dismissal. A replacement whose mount path is also the last saved result remains searchable by name. Connections keeps the list in place while Refresh available disks reads it again. Refresh is independent of service status, web access and ignored findings. A failed refresh leaves the earlier rows visible with their actions unavailable until a successful refresh.

Live QA used the 466 Swift sources in an isolated Debug app with the exact signed packaged helper. Two owned APFS disk images traded the same mount path while the original choice was visible, first in Spotlight and then in Connections. Each stale action reported a changed location, read zero files and preserved the last scan ID and identity. Reopening Spotlight and refreshing the Connections card each enabled a successful scan of the newly listed filesystem. The Connections header, refresh button and target row stayed at the same measured bounds after the refresh. A mounted NFS row opened the chooser. Its contents were never selected.

The full Swift run passed 858 XCTest and 267 Swift Testing cases with seven opt-in skips. The final shortlist reran 81 XCTest and 44 Swift Testing cases after the Spotlight list and refresh layout assertions were finished. All 30 Go packages, race checks for storage, volume, walk and server, unchanged generated web types, and the packaged bound-scan smoke passed. The two APFS fixture files retained their SHA-256 contents. Prepared builds 465 and 466 passed strict signature verification.

In 24 sequential warm loopback samples per route, median response time was 0.42 ms for `/volumes` and 0.47 ms for `/storage/disks` on this machine. These samples cover local inventory response time. Real provider traversal, physical disk disconnects and UI frame pacing remain open. The test images were detached and 1.66 GiB of owned temporary output was removed.

## Mounted disk choice

Build **0.8.219 /465** records the directory and volume identity of a local disk before showing it in the location chooser. The metadata descriptor must still describe a mount at the listed path. A leftover directory therefore cannot be presented as that mount. Selecting the row sends this complete identity with the selection request. The service compares it against the opened directory, and the native UI checks the returned identity before admitting a scan. Verified disk selection needs one request and does not reload the whole catalog. Network mounts are listed without the new eager identity probe and use the explicit Choose folder path. Disk rows from older services without the identity use the same path.

The server regression initially accepted a directory replacement with HTTP 200. It now refuses the stale identity. The signed helper also rejected a bare directory left after detaching an APFS image, then rejected a second image at the identical mount path with matching display fields. Both refusals left the saved scan intact. After explicit reselection, the saved result contained the second image’s full identity. Both images’ authored file bytes matched after reattachment. Twelve warm catalog reads in this fixture had a median of 0.50 ms.

The live native chooser reproduced the same substitution while the original disk row was visible. The row selection reported the change, kept Scan location disabled and left the previous result intact. Refresh and reselection enabled Scan, with the footer actions at their original positions. The new result contained exactly the replacement disk’s identity. This used production Swift UI in Debug, the signed 465 helper and owned APFS images. The existing platform focus ring on Choose folder was visible in the live sheet.

All 30 Go packages and race checks for storage, server and walk passed. The full Swift suite passed 854 XCTest and 267 Swift Testing cases, with seven opt-in skips. Prepared builds 464 and 465 passed strict signature verification. The test images were detached and 1.60 GiB of temporary build and fixture data was removed.

Build 465 still captured Connections and Spotlight disk shortcuts by path. Build 466 covers those shortcuts above. Actual cloud providers, network mounts, and physical removable drives still need acceptance runs.

## Behavior

Selecting a catalog row now rereads its observation and captures the native root identity before enabling Scan. Folder capture sends the catalog device/inode observation; the service rejects a different object rather than capturing its replacement. The response must report the matching observed object as well: older services that ignore unknown request fields cannot silently pass this check. Capture is metadata-only and does not start scanning. A prepared identity belongs to its originating connection and selected row; refresh, choice changes, dismissal, cancellation or connection changes retire it. A failed retry clears the earlier prepared identity.

After sheet dismissal the native app sends the prepared identity through the dedicated `/storage/scans` route. An unsupported service produces an update message; no fallback to ordinary path-only `/scans` is attempted. Custom-folder intake captures identity before admission. Spotlight and Connections carry their verified row identity to the same endpoint. Same-root rescans retain the saved `Meta.rootIdentity`; another root never inherits it. Existing unbound default/root workflows remain available.

Bound scans currently perform a full walk, including when requested from Check for changes; starting-state feedback reflects the full operation. Descriptor-bound incremental performance remains an open item, not a claim of equivalent incremental latency. Capture and scan observations are not removal authority, provider ownership proof or a transactional filesystem snapshot.

The chooser retains its existing 740 × 548 geometry, fixed footer and scrollable location list. Busy/capture/update feedback occupies the existing footer instead of inserting another panel. No source/feature was removed.

## Verification

- **40 distinct native test functions passed:** nine picker-state, six bound-command, sixteen connection-ownership, seven palette and two native layout functions. The layout functions cover light/dark loading/empty/error/loaded/checking/placeholder/offline presentation and scrolling an 80-folder list to its last row without moving actions.
- Selection tests include held metadata responses, changed choices, connection retirement, dismissal, cancellation, mismatched response paths, 404/405/503/409, old-identity clearing and catalog-observation transmission. Command tests verify the full route/body, saved-identity rescan, different roots, truthful running acknowledgement, unsupported-route refusal and cancelled/retired custom-folder intake.
- Two affected Go HTTP/native-filesystem functions passed with the race detector: matching/mismatched catalog observation without scan side effects, plus replacement rejection retaining the last result. Earlier engine walk/app/server verification remains in [the engine contract](native-bound-scan-root.md).
- Final native log: `/tmp/ebb-bound-picker-contract-final.log`; focused server log: `/tmp/ebb-bound-picker-go-final.log`. Earlier 38- and 39-function runs also passed. The final run includes missing/mismatched object observation from an older capture endpoint.

## Limits

Live QA capture again returned `Computer Use server error -10005: cgWindowNotFound`. The running QA bundle remains 339; no claim is made for live 340–343 interaction, visual acceptance or frame-time behavior. Actual provider/offline/disconnection/unsupported-filesystem journeys, native end-user error clarity, full performance/lifetime audit and broader source coverage remain open. No real user data or installed service was used by these tests.

## Prepared packages

- **0.8.97 /343** packages both changes; **0.8.96 /342** preserves the intermediate `9d86f69` checkpoint. The normal installed target and running QA remain unchanged.
- App and bundled-helper strict signatures pass. All **69 prior bundles /345 files** have unchanged file sets and byte hashes, including 342.
- `scripts/native-bound-scan-smoke.py` passed against the 343 bundled helper using only its own temporary home and sandbox. It verifies matching/mismatched catalog observations, no scan side effect from selection, full bound scan and rescan with persisted identity, replaced-root rejection, unchanged previous results and byte-for-byte preservation of both fixture trees. Its owned process stopped and fixture was removed. Log: `/tmp/ebb-343-bound-smoke.log`.
- Release and cleanup details: [native-build-343.json](native-build-343.json). This packaged HTTP/native-filesystem check does not substitute for live native input or real cloud providers.
