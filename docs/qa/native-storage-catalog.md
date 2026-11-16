# Optional storage source catalog — foundation

November 16, 2026. Source implementation only; prepared 0.8.94 /340 and the QA application were not replaced. Parent workstream 6 remains open, as do the other six workstreams.

## Implemented boundary

`internal/storage` supplies `GET /api/v1/storage/locations` through the existing machine-token-only route wrapper. Missing/wrong credentials return 401; paired web tokens return 403. macOS advertises `storage-location-catalog-v1`. This is a display catalog, not scan, review or removal permission. Existing `/sources` package inventory and `/volumes` responses are unchanged.

The response has `checkedAt`, `disks`, `folders`, `issues` and `truncated`. Each folder has a name/path, origin, state and optional observation. Origins distinguish `file-provider-container` from `conventional-location`; neither establishes provider identity or ownership. States are `observed`, `placeholder` and `unverified`. Failures distinguish permission requirements, an unfollowed alias and unavailable metadata. A missing conventional location is omitted; a failed discovery container is reported rather than disguised as an empty successful search.

- Mounts use the existing non-waiting macOS mount table. Network/read-only flags remain filesystem facts, not claims that a folder is unsynced.
- At most 64 immediate CloudStorage entries are considered. One extra directory name detects truncation; no child is enumerated. Files are omitted after directory metadata inspection.
- Fixed candidate locations cover iCloud Drive plus conventional Dropbox, Google Drive, OneDrive, Box, Box Sync and MEGA names. Custom paths and alternate legacy names are not silently claimed as covered.
- The native reader requires successful no-materialization policy setup. Metadata is read through the existing descriptor-only native stat primitive; symlink components are not followed. A dataless or native sync-root discovery container is not enumerated.
- The opened container's device/inode and dataless flag are checked. An observation change on reread discards its names. Bounds, cancellation checks, UTF-8 validation and explicit unknown states apply throughout.
- A folder observation's device/inode string is a point-in-time display identity, not a persistent volume UUID or a trusted removal token. A false native sync-root flag does not prove that descendants or ancestors are unsynced.

## Verification

Focused normal tests passed across `internal/storage`, `internal/walk` and `internal/server`. Focused race-enabled tests then passed across the same three packages, including existing inspection-provenance regressions and the full missing/wrong/paired-token route matrices. A subsequent race-enabled native catalog integration test also passed.

Owned temporary fixtures and injected metadata cover:

- unknown provider names, conventional names without provider proof, permission errors, missing paths, files and aliases;
- bounded oversized discovery, escaping/invalid names, cancellation before the next candidate and visible discovery failure;
- real native directory observations, leaf/ancestor symlink refusal, replacement identity and disappearance;
- nonrecursive name enumeration; injected dataless/sync-root/unknown metadata refuses opening the container;
- replacement during enumeration discards previously collected names;
- the production catalog over a physical temporary home with CloudStorage, iCloud and Dropbox-shaped directories, a regular file and a symlink;
- authenticated response shape and no implicit scan initiation.

Logs: `/tmp/ebb-storage-catalog-test.log`, `/tmp/ebb-storage-catalog-race.log`, `/tmp/ebb-storage-native-fixture.log`. Linker output includes the existing duplicate `-lobjc` warning; tests exit 0. No real provider contents, user cleanup targets or application bundles were modified.

## Still required

Native source chooser with stable loading/error/result geometry, explicit custom folder intake, optional selection and clear sync consequences. Bind selected roots to the appropriate volume/object identity at action time and invalidate on disconnect/replacement; catalog observations are insufficient for that. Complete actual provider placeholder/offline/permission/disconnection journeys before claiming provider support. A cancelled context stops subsequent work but cannot interrupt an already blocked filesystem syscall; native/provider latency and whole-app resource budgets remain unmeasured here. Container/native-flag refusal tests use injected flags and are not a real File Provider integration test.

No removal guards changed. Existing inspection/sync protection remains authoritative. This checkpoint does not deliver or narrow the full optional cloud/external support requirement.
