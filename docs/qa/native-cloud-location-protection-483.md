# Cloud folder choices and cleanup protection

Build **0.8.237 /483** uses the same conventional locations for the optional source catalog and cleanup protection. The shared definitions cover the CloudStorage and Mobile Documents namespaces and the conventional home folders for Dropbox, Google Drive, OneDrive, Box, Box Sync and MEGA. A conventional name is enough to keep items in that scope and is still only a hint about the provider. The cleanup guard checks the presented and resolved paths and recognizes matching directory identities.

The location catalog advertises which cloud rows have this protection. The native chooser explains that cleanup keeps files there and that scans report local disk use. When the background service does not send the new field, the chooser uses the earlier wording about syncing. Catalog selection, bound scan identity and online-only item handling use the existing scan path.

## Verification

- The baseline reproduced the same behavior in a Go test and the signed 482 helper. A bound scan of an owned `MEGA` folder listed the exact test file and its cleanup plan treated it as eligible. No cleanup was run. The adjacent `MEGA archive` folder was independently eligible.
- Go tests passed in all 30 packages. The cleanup, storage, server and app suites passed with the race detector. `go vet ./...` passed.
- The signed 483 helper repeated the bound scan, including the catalog folder observation. The same file remained visible and its review marked it kept. A broader owned-home scan still allowed the adjacent local file. Both input files retained their hashes in both builds. The separate packaged bound-scan smoke passed folder replacement refusal and recovery by explicit re-selection.
- Fifteen Swift cases passed. The mounted chooser shows the protection copy and Scan location within the sheet in both appearances. A response with the old schema still decodes and keeps the earlier copy.
- In the isolated foreground app, the chooser showed the exact MEGA location and its protection, then scanned only that selected folder. Opening the file from Storage and preparing its review showed **Kept** and a disabled confirmation. Discard left both fixture files byte-identical and the engine's operation log absent. The file details and Browse still offer generic cleanup selection and explain the protection at review time. Make the reason visible at the earlier decision point as part of the source-aware Browse follow-up.
- The exact 483 helper passed the native integration suite, including separate fixture Trash and byte-for-byte undo. Both app bundles passed strict signature verification. Build 482's recorded metadata and executable hashes matched.

The fixture uses normal local directories with conventional names. Live provider registration, customized sync roots and offline or unpublished File Provider behavior need separate checks. A catalog row still has no authority to remove files. The change applies to the packaged helper and other connections using the updated engine.
