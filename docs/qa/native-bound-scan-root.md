# Descriptor-bound scan roots — engine contract

November 16, 2026. Engine implementation `49c5b4b`; dedicated admission route `9b2548d`. Native integration is now packaged in 0.8.97 /343 (`9d86f69`, `454d5df`); see [client and package verification](native-bound-source-picker.md). Workstream 6 remains open.

## Implemented

An optional bound scan checks the identity of the directory descriptor actually opened, including filesystem volume UUID, device, inode and generation. Metadata capture and opening refuse symlink components, require a directory with downloaded metadata and establish the native no-materialization policy. Missing/zero/unavailable volume UUID is a failure, not permission to fall back to path-only scanning.

The scan retains one root descriptor until all readers finish. Normal child opens remain descriptor-relative. When the usual open-directory budget is exhausted, path fallbacks now open relative to this retained root rather than reopening the displayed absolute path. Bound reads also refuse a changed device or dataless directory. Thus replacement at the displayed path cannot redirect these reads to a replacement tree.

Bound root read failure is a terminal error rather than an ordinary denied-folder result. Cancellation drains workers and releases both retained root and child descriptors. The root path is revalidated after enumeration, before analysis and before saving. A changed/unavailable root produces no new published scan; the previously saved scan and history remain available. Bound scans force a full walk; generic and incremental readers cannot silently discard the constraint. Ordinary unbound scan/inspection behavior remains supported.

Saved metadata includes optional `rootIdentity` for bound results. This is the observed root identity, not an authorization token or a transactional filesystem snapshot. Files can change during enumeration, and the namespace can change after a successful observation. Removal still requires its existing independent guards/review.

## Native-client protocol

1. After an explicit source choice, machine-token-only `POST /api/v1/storage/selection` with `{"path":"/absolute/selected/folder"}` captures an identity without enumerating file contents or starting a scan. The response contains `path`, an opaque `identity` and the captured `objectIdentity`. For a catalog folder, send its observation as `expectedObjectIdentity` and require the same `objectIdentity` in the response; missing/mismatched acknowledgement must not enable scanning.
2. Retain that selection with its originating engine connection; invalidate it on a changed choice, refresh/identity change, cancellation or reconnection. Reconcile it with the displayed catalog observation rather than silently accepting a different folder at the same path.
3. Submit `root` and `expectedRootIdentity` to machine-token-only **`POST /api/v1/storage/scans`**. Missing identity/root is refused. Full scanning is enforced even if a caller sends `full:false`.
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
