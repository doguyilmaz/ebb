# Private app-inspection groundwork after 0.8.34

This is **unshipped groundwork**, starting from `723c92f` on `feat/native-workspace`. It does not yet make the Apps Library or removal flow independent of a scan. The current prepared app remains 0.8.34 /280. No version/build bump, GUI copy, service change or new package was made for this stage. Work stays in the same checkout, without a worktree.

## Required end state

A person should be able to choose/drop an app, inspect its bundle and related files, adjust what stays, and reach a native review without first scanning the whole disk. Existing Library browsing/export/reset/removal, Homebrew Updates and full scan views must remain. That review must carry enough trusted evidence for an explicit Trash plan, revalidation, operation receipts and undo; it cannot simply bypass the current scanned-root guard.

The existing app planner obtains app/related-file membership and sizes from the published tree. Execution refreshes that main snapshot and applies its roots/configuration guards. A live app chooser alone cannot safely substitute a handful of unverified path strings for that relationship.

## Implemented now

`walk.Inspect` uses the existing native/generic readers with explicit selected files/subtrees. Reached ancestors may be enumerated to find selected entries; unselected subtrees are not descended, counted or added. Selection is bounded to 4096 plain absolute paths and 1 MiB of combined path bytes. Empty/outside/unclean/NUL selections are rejected. A resolved I/O root preserves the caller's display path; descendant symlinks are not followed.

Selected subtrees retain their normal folded-small-file behavior and hardlink/clone accounting. An individually selected small file has an explicit evidence node. Ancestors are marked `FlagPartial`; the root also carries a volatile `FlagInspection` context. Copied contexts retain those flags. Saving any partial/inspection tree as a complete persisted scan is refused before output, and incremental update of an inspection context is refused. Ordinary scans keep their existing path and remain saveable.

Planner small-file fallback now requires an actual readable, non-mount, non-partial directory. A symlink node is not proof that a descendant file was scanned. A partial folder itself cannot become a removal target. App matching reads only recorded children under partial Library places and cannot offer uninspected siblings or a partial ancestor as a whole target. A private inspection cannot establish a complete installed-app/orphan inventory.

The later [descendant-boundary fix](native-app-inspection-boundaries.md) also refuses enclosing sync/partial folders and preserves offline-file evidence inside selected subtrees.

Visited cloud-root/mount flags are retained. Offline/dataless folders are left unread and marked partial in inspections. The own-Trash permission fallback respects the selected user/path boundary. This does not establish cloud/mount provenance for ancestors outside the chosen inspection root; the direct app bridge must validate its per-volume roots/ancestors before authorizing operations.

## Checks and measurement

The full Go suite passed **29 tested packages**, `go vet ./...` passed, and focused race checks passed across walk/clean/apps/tree. Thirteen new regression functions exercise default Darwin and generic readers, excluded branches and prefix neighbors, individually selected small files, alias roots versus descendant symlinks, unseen hardlink copies, cancellation/descriptor cleanup, cloud/mount/offline metadata, own-Trash fallback, persistence/update refusal, planner evidence and app-data/orphan boundaries. Cloud/offline/mount branch fixtures use controlled metadata; no real cloud folder or volume was altered.

A warm owned fixture contains an app, one related cache directory, one preference file and 200 unrelated directories with 2000 files. Three batches of five iterations report:

| Reader operation | Directories | Files | Median milliseconds |
| --- | ---: | ---: | ---: |
| Full fixture scan | 209 | 2049 |4.4268 |
| Selected-location inspection | 8 | 49 |0.3193 |

This measures only file walking on this M2 Pro/APFS fixture. Catalogue/Info.plist parsing, requests, app review, plan execution, UI, cold disk loads and real-user scan latency are excluded. It is not an end-to-end app speedup or global memory/leak claim. Native Swift and web sources did not change; their build 280 checks remain prior evidence and were not rerun as new checks here.

## UI/UX direction

| Before | Next required behavior | Why |
| --- | --- | --- |
| Choose app only resolves an already-scanned app | A chosen app starts a separate owned inspection | Ordinary app maintenance should not require an unrelated full scan |
| Missing measurement could look like zero bytes | Explicit unknown/reading/partial size states | Avoid misleading storage totals |
| A targeted read could overwrite the global scan | Separate expiring app-inspection context | Keep map/history/browsing and scan provenance coherent |
| A partial app list could imply exclusive data ownership | Independent installed-app metadata catalogue and conservative shared groups | Inspection of one app does not prove another app has no claim |

These UI rows describe required follow-up, not implemented screens. No new screenshot or live UI validation is claimed for this backend stage.

## Required bridge before the feature is complete

1. The [bounded metadata catalogue](native-app-catalogue.md) and [live related-file/collision discovery](native-app-related-discovery.md) are implemented and checked. Connect them to the private measured inspection. Shared/colliding and group-container data stays conservative even when some bundle metadata is unreadable; catalogue completeness covers requested roots only.
2. A native selected-location/ancestor provenance helper is implemented in [the next provenance stage](native-app-inspection-provenance.md). Bind it before measurement and again during review/execution; choose verified per-volume roots and consistent display/firmlink coordinates. Do not merge different-device inode groups into a single-device tree. Missing, alias, offline or incomplete locations need an explicit outcome.
3. Keep a bounded expiring inspection identity with app metadata/configuration and exact allowed target roots. A client-selected path must belong to that inspected app context; `FlagPartial` is evidence shape, not an ownership grant.
4. Bind trusted plan creation/execution to that context and revalidate it, while reusing the existing admission/work lease, protected locations, shared-data policy, approval and single-use operation rules. This must work without a prior global scan and must not silently replace one.
5. Keep Trash receipts/undo and distinguish successful removal from failed follow-up. Refresh a compatible global snapshot only when available; preserve every recorded outcome if persistence or subsequent inspection fails.
6. Wire the native Library/chooser/drop/inspector/review states with stable geometry and owned cancellation. Preserve current browsing and all existing actions; verify fixture app removal/reset/undo before host operation or release claims.

[Machine-readable evidence and cleanup](native-app-inspection.json).

## Completed-artifact cleanup

After the owned jobs ended, **95.62 MiB allocated** of the exclusively created Go race cache were removed after checking its recorded directory identity. Test fixtures were cleaned by their owners. No Swift build products or new app bundles were created; current packaged apps, private QA, installed service and unrelated folders were preserved. No worktree was created.
