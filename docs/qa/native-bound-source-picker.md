# Native bound source selection

November 16, 2026. Sources `9d86f69` and `454d5df`. This advances workstream 6; all seven parent workstreams in [the remaining-work index](../NATIVE-REMAINING.md) remain open or partial.

## Behavior

Selecting a catalog row now rereads its observation and captures the native root identity before enabling Scan. Folder capture sends the catalog device/inode observation; the service rejects a different object rather than capturing its replacement. The response must report the matching observed object as well: older services that ignore unknown request fields cannot silently pass this check. Capture is metadata-only and does not start scanning. A prepared identity belongs to its originating connection and selected row; refresh, choice changes, dismissal, cancellation or connection changes retire it. A failed retry clears the earlier prepared identity.

After sheet dismissal the native app sends the prepared identity through the dedicated `/storage/scans` route. An unsupported service produces an update message; no fallback to ordinary path-only `/scans` is attempted. Custom-folder intake, Spotlight disk actions and Connections disk actions capture identity before admission. Same-root rescans retain the saved `Meta.rootIdentity`; another root never inherits it. Existing unbound default/root workflows remain available.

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
