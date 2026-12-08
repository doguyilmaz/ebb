# Storage source workstream: current boundaries

Source investigation and initial implementation, November 16, 2026. No complete provider coverage or deletion permission is inferred from the findings below.

## Current authoritative behavior

`internal/volume/mounts_darwin.go` uses `getfsstat` with MNT_NOWAIT. `volume.Disks()` exposes mounted filesystems, boot/read-only/network flags and capacity through authenticated `GET /api/v1/volumes`. Swift `MountedDisk` and the Settings/Spotlight lists consume it. A synced folder such as a File Provider domain can live within the startup filesystem and therefore need not appear as a separate disk. The existing volume list is not a provider inventory.

`internal/walk/inspection_location.go` verifies displayed/resolved ancestors and native dataless/sync-root provenance before private inspection. The scanner skips dataless directory traversal and does not count undownloaded file bytes as allocated bytes. Selected placeholders remain incomplete evidence. Cleanup also retains protected CloudStorage/Mobile Documents and a finite legacy-name list. Keep these boundaries; provider listing must not authorize removal or bypass inspection.

## Native metadata semantics

Apple documents [volumeIsLocalKey](https://developer.apple.com/documentation/foundation/urlresourcekey/volumeislocalkey) as local-device membership; it is not proof that content is unsynced. [isUbiquitousItemKey](https://developer.apple.com/documentation/foundation/urlresourcekey/isubiquitousitemkey) identifies iCloud membership, not all third-party providers. [URLResourceKey](https://developer.apple.com/documentation/foundation/urlresourcekey) distinguishes volume identity, removability and mount triggers. Do not label a path safe/local merely because one of these optional values is absent or false.

## Next implementation and verification

The initial bounded catalog is implemented and tested: [catalog evidence](qa/native-storage-catalog.md). It separates mount records, conventional path candidates and native metadata, with an authenticated machine-token-only endpoint. Prepared 341 adds the [native source chooser](qa/native-storage-picker.md), including the existing native custom-folder intake and stale-result checks. Live interaction, atomic action-time root binding and the complete custom-root/provider lifecycle below remain open.

The engine-side [bound scan contract](qa/native-bound-scan-root.md) is now source-tested: capture directory/volume identity, admit through `/storage/scans`, pin root-relative reads and reject changed-root publication. Native integration and actual provider/removable-volume verification are next; the 341 chooser does not yet submit this constraint.

Build one optional source chooser that distinguishes mounted disks from explicitly selected/provider folders, with truthful path, availability, read-only/network/sync metadata and unknown states. Use bounded metadata-only discovery; never recursively inventory or download providers just to populate the chooser. Bind scope to filesystem identity and invalidate on disconnect/replacement. Display sync-deletion implications at the actual action boundary. Existing scan, inspection and removal rules remain authoritative until provider-specific handling has independent correctness evidence.

Cover iCloud, Google Drive, Dropbox, Mega, unknown/custom provider roots and removable/network locations; include legacy/custom installations rather than relying solely on CloudStorage naming. Verify offline/placeholder behavior, permission failure, mounted identity replacement, symlink aliases and disconnection with fixtures first and optional real read-only journeys. Explicit optional support remains the final goal; the present investigation is not delivery of that feature or a reason to narrow it to metadata indefinitely.
