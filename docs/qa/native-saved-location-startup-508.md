# Recover a saved scan when its location is already missing at startup

Build **0.8.262 /508** opens the saved workspace from the connection snapshot. A compatible service then verifies the saved path and filesystem identity with one metadata request. This reuses the bound selection endpoint, whose Darwin implementation disables dataless materialization and checks the directory descriptor and volume UUID. The request never starts a scan. A changed connection or replacement scan cancels its result.

A confirmed missing location keeps the saved overview and offers the location chooser. Browse List distinguishes an unavailable source from a different source at the same path. Rings and the other saved views remain available. A connection error or unsupported route leaves the existing behavior in place.

## Verification

- The baseline build 507 opened a saved APFS subfolder after its image had already been detached. It displayed the earlier file and the normal scan button. Build 508 opened the same saved result with a recovery action. Canceling the chooser preserved the result. Browse List reported the unavailable source and View saved map reopened Rings with the original file.
- Build 508 opened again with a different APFS image at the same mount path and the same subfolder name. Browse List reported “Scan location changed”. The native folder picker selected that subfolder explicitly and the next scan returned its one file with a new identity. Another cold launch with the new disk still mounted returned the normal scan action. Ejecting it while the app was open restored the saved-scan state.
- Both test files matched their original bytes. The saved metadata and tree matched while recovering, and the service recorded no cleanup. Both images were detached and the fixture service exited on quit. The prepared app and the isolated clone passed signature checks. Helper hashes and unsigned desktop payloads matched after normalizing the signature segment’s allocation size. Build 507’s metadata and executable fingerprints matched their pre-build values.
- The startup regressions held the metadata response while the connection and saved snapshot became available. They also checked the exact request, exclusion of unbound and older sources, successful identity matches, ambiguous service errors, and rejection of replies from a superseded snapshot or connection. Existing mounted geometry checks kept the Storage anchors and excluded an outer scroller.
- The full Swift run counted 931 XCTest cases with seven opt-in skips and passed 286 Swift Testing cases. The native integration sweep passed against the prepared helper, including byte-for-byte Undo in a separate fixture.

These checks use APFS disk images. A physical removable device, an unmount overlapping scan publication, and live provider or network disconnects require separate verification.
