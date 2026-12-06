# Keep the diagnosis when a bound scan cannot continue

Build **0.8.546 /792** can diagnose an online-only folder or a disk without a verifiable identity while choosing a source. A scan started with an earlier selection reports a generic location error if that source no longer supplies its identity. Build **0.8.547 /793** also preserves the specific diagnosis in the terminal scan status. Scan details shows the corresponding recovery action.

The helper still requires the selected root identity at scan admission and before publication. If the first directory read is refused, only a metadata observation can refine the diagnosis. The no-materialization policy applies to that observation. A failure supplies no new identity, scan result, or review authority. The client only resumes live actions when a separate request verifies the original saved identity. The recorded scan and checked paths stay available.

## Verification

- An owned local APFS folder was scanned through each exact packaged helper. An owned read-only ISO-9660 image was then mounted at the same path and both a full scan and a check for changes were requested using the earlier APFS identity. Build 792 published `scan-location-changed`. Build 793 published `scan-location-identity-unavailable`. Both preserved the original `last.json`, `last.tree` and fixture bytes. The original folder was restored and verified by metadata without a new scan. Both ISO mounts were detached.
- 39 XCTest and 26 Swift Testing functions passed. Native transport tests deliver both terminal reasons through the `scan.done` path. They verify that the notice and saved issue stay visible, cleanup becomes unavailable, and a matching identity clears recovery while preserving the draft. The mounted Scan details fixtures check the existing recovery controls at 360 points in light and dark. The mount test now holds its verification response so it can observe the request before completion.
- All 30 Go packages and `go vet` passed. The walk, app and server race suites passed. The signed candidate passed seven additional packaged bound-scan checks covering handling of a replaced folder, exact review, duplicates and recovery. The 792 and 793 bundles passed strict local signature verification.

The online-only transition was covered by controlled status responses and the native recovery model. The real filesystem replay covered the missing volume identity. It used a disk image and no live provider or physical media. This release did not measure scan speed or foreground frame pacing.

[Finder comparison](<../../dist/Compare Apps/05 Önce ve sonra/792-793>)
