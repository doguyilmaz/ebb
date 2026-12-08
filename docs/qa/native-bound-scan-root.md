# Descriptor-bound scan roots — engine contract

November 16, 2026. Engine implementation `49c5b4b`; dedicated admission route `9b2548d`. Native integration is now packaged in 0.8.97 /343 (`9d86f69`, `454d5df`); see [client and package verification](native-bound-source-picker.md). Workstream 6 remains open.

## Implemented

An optional bound scan checks the identity of the directory descriptor actually opened, including filesystem volume UUID, device, inode and generation. Metadata capture and opening refuse symlink components, require a directory with downloaded metadata and establish the native no-materialization policy. Missing/zero/unavailable volume UUID is a failure, not permission to fall back to path-only scanning.

The scan retains one root descriptor until all readers finish. Normal child opens remain descriptor-relative. When the usual open-directory budget is exhausted, path fallbacks open relative to this retained root. Bound reads also refuse a changed device or dataless directory. The retained descriptor keeps these reads on the selected tree during a path replacement.

Bound root read failure is terminal. Cancellation drains workers and releases both retained root and child descriptors. The root path is revalidated after enumeration, before analysis and before saving. A changed or unavailable root leaves the previous scan and history available. The generic reader is incompatible with identity binding. Build 459 adds descriptor-relative update reads for eligible selected folders.

Saved metadata includes optional `rootIdentity` for bound results. This is the observed root identity, not an authorization token or a transactional filesystem snapshot. Files can change during enumeration, and the namespace can change after a successful observation. Removal still requires its existing independent guards/review.

## Native-client protocol

1. After an explicit source choice, machine-token-only `POST /api/v1/storage/selection` with `{"path":"/absolute/selected/folder"}` captures an identity without enumerating file contents or starting a scan. The response contains `path`, an opaque `identity` and the captured `objectIdentity`. For a catalog folder, send its observation as `expectedObjectIdentity` and require the same `objectIdentity` in the response; missing/mismatched acknowledgement must not enable scanning.
2. Retain that selection with its originating engine connection; invalidate it on a changed choice, refresh/identity change, cancellation or reconnection. Reconcile it with the displayed catalog observation rather than silently accepting a different folder at the same path.
3. Submit `root` and `expectedRootIdentity` to machine-token-only **`POST /api/v1/storage/scans`**. Missing identity/root is refused. `full:true` requests a complete walk. With the `bound-scan-update-v1` capability, `full:false` can check the live change history and fall back to a full bound walk. Older services always use a full walk for bound requests.
4. **Never downgrade this request to `/scans` on 404 or other failure.** Older engines ignore unknown JSON fields, so using only the old route would not enforce the new contract across an engine replacement. The distinct route makes an unsupported old engine refuse the operation instead. The `bound-scan-root-v1` capability describes support.
5. Carry the observed identity through subsequent relevant native rescan workflows and custom folder intake. Keep update/access/unsupported-filesystem outcomes visible within stable panel geometry. The older 341 preflight reread alone was insufficient; the integrated flow is in 343.

## Verification

Eight new native/fixture test functions cover successful identity-bound scans, altered volume UUID, generic/incremental refusal, missing/replaced/aliased root, a forced descriptor-budget fallback after replacement, mid-scan replacement, cancellation and descriptor release, persisted root identity, pre-analysis replacement with byte-identical retained `last.tree`/`last.json`/history index, asynchronous admission failure and HTTP selection/admission. Volume replacement is simulated by changing the identity constraint; no real disk was unmounted.

- Focused race checks passed across walk/app/server, including both authentication matrices.
- Full race suites passed for `internal/walk`, `internal/app`, `internal/server`: `/tmp/ebb-bound-root-race-full.log`.
- Complete Go tests passed in **30 tested packages**: `/tmp/ebb-bound-root-full-verified.log`.
- The subsequent distinct-route change passed affected HTTP admission/authentication/ordinary-scan race tests: `/tmp/ebb-bound-root-route-final.log`.
- TypeScript contracts were regenerated for the two optional API fields; no web presentation behavior changed.

The first broad run exposed an early-cancellation compatibility regression and a stale generated TypeScript contract. The cancellation fast path was restricted to bound scans, preserving the existing inspection session/Wait contract; generated types were refreshed before the successful broad run. No fixture test expectation was weakened.

## Remaining evidence

Native chooser/rescan/custom-location and disk actions are now connected to the contract; owned fixture checks against the packaged helper pass. Live native UI and real provider verification remain outstanding. Actual provider/offline/removable-volume disconnection, unsupported filesystem UX, kernel-call latency/cancellation and live native interactions are still required. A context cancellation cannot itself interrupt a blocked filesystem syscall. This work is not full cloud provider support, a whole-app leak result or a complete safety audit. The engine-only commits changed no current/retained .app bundle or user data; later packages preserve their predecessors.

## Live refresh for a selected local folder

Build 459 permits reusing a selected folder’s baseline in the helper that created it. It requires the recorded root identity, the system data volume’s current journal identity, accepted ancestor metadata and a live watcher with an acknowledged delivery boundary. The original walk must have seen no mounted child, sync root, undownloaded item or read problem. Changed paths open relative to the same verified root descriptor. A read error or a storage boundary encountered during the update discards the working tree and starts a new bound full walk. A changed root rejects the request. A reboot, service restart, different volume or incomplete change stream uses the full walk. The regular local change-check route also inherits the saved identity when checking the same root.

The watcher uses host-wide FSEvents IDs. For a selected folder, the optimization is limited to the live system volume stream. Attached disks use the bound full walk because the history may have come from another host. FSEvents is advisory and the existing full-scan option remains available. [Apple FSEvents programming guide](https://developer.apple.com/library/archive/documentation/Darwin/Conceptual/FSEvents_ProgGuide/UsingtheFSEventsFramework/UsingtheFSEventsFramework.html)

The native journal regression compares every reachable node with an independently completed full scan, while checking that the prior published tree stays unchanged. A restart fixture verifies that a file added while stopped appears after a full bound walk with the saved identity. Both cases passed five race-enabled repetitions. The signed 459 helper passed the selected-root and app-removal integration smokes. An APFS disk image exercised the other-volume fallback, detach, byte-identical saved scan/history and reattachment after explicit selection. Mounting a second APFS image inside an already scanned local tree caused a full walk and excluded the nested volume’s file. Physical drives and live sync providers need their own acceptance runs. [Timing and reproduction](native-file-workload.md#selected-folder-refresh)

All 30 Go test packages passed, as did the race suites for the walker, app, server and FSEvents. The macOS suite passed 845 XCTest cases and 266 Swift Testing cases, with seven opt-in XCTest skips. Native transport tests check both capability variants, the requested route and full flag, and retention of the saved identity. Older engines continue to show the full-scan action for bound locations.
