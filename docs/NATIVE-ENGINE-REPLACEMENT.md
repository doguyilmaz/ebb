# Native engine replacement — implementation plan

Current checkpoint: 2026-11-14, `0.8.10` / `256`, `feat/native-workspace`. This remains unfinished work within the broader native product goal. No worktrees, installed-service migration or user-data cleanup.

## Completed building blocks

- Engine process identity/reconnect and capability checks.
- Cooperative shutdown closes heavy-operation admission and joins HTTP handlers, work callbacks and watchers.
- A shared nonblocking operation lease serializes updated heavy writers; each work owner refreshes the saved base.
- Idle prepare/abort/commit checks this engine's pending reviews under the admission mutex, holds that shared lease for at most 30 seconds, and stops the owning foreground/daemon server normally after acknowledgement.
- Whole serving-lifetime ownership now serializes bootstrap, token creation and instance-owned discovery cleanup. A waiting daemon also owns its status. Native concurrent launchers reuse the winning engine and stop only their losing child.
- Regression and packaged foreground-process evidence is recorded in [shared operation ownership](qa/native-shared-operation-ownership.md) and [idle handoff](qa/native-idle-engine-handoff.md), and [startup ownership](qa/native-engine-startup-ownership.md).

## Completed: one engine owns discovery and bootstrap

The different-port, token and failed-startup discovery races were reproduced and fixed. Ownership extends from bootstrap through handlers, callbacks, watchers and matching-record cleanup. The final 0.8.6 /252 package passes same-port/different-port native launcher pairs with fresh/dead records. Losing or reused connections preserve the actual owner. See the startup-ownership evidence above for test scope and legacy limitations.

## Completed: coordinated service definition replacement

Updated engines advertise `service-transition-v1`. Install/restart/uninstall now share one controller that verifies the candidate, snapshots the definition and launch/login state, reserves an idle cooperating target, stages the new definition, commits shutdown, unloads the job and awaits its exact process exit before bootstrapping. Verification requires the intended program/version/capability. A shared/exclusive `service-transition.lock` excludes heavy work and plan construction/approval throughout the change and rollback; it stays owned across the detached controller's inherited descriptor.

Failed activation restores the previous definition and launch/login choice. A failed restore retains a private backup; `ebb daemon recover` retries it. Interrupted controller journals become failed/recoverable only after the transition lease is free. The GUI starts its bundled helper directly, tracks a local bounded journal through HTTP loss and offers a fixed status/footer with optional details, log and restore action. Sample-workspace service controls stay disabled. The HTTP service routes also use a detached controller; raw `kickstart -k` was removed from the real restart path.

Injected launchctl/process fixtures cover replacement and recovery. Actual inherited-descriptor child and authenticated loopback RPC tests cover controller boundaries. Packaged foreground-engine smoke covers ordinary operations, ownership and idle handoff. This does **not** yet provide live launchd replacement evidence: the installed legacy `0.1.6` service stays untouched, and live older/unknown owners are refused. See [service-transition evidence and limits](qa/native-service-transition.md).

## Next: live service and artifact-update validation

Use a dedicated macOS QA login/account or isolated labelled test service to validate actual launchd KeepAlive, loaded-but-disabled jobs, launch/login restoration, app quit and power/failure recovery. Do not migrate the installed overnight legacy service. Definition rollback does not preserve old executable bytes after an external app/package update overwrites them; artifact staging/retention, notarized distribution and crash/power-loss recovery still need their own implementation and validation.

## Native update and review lifecycle

Model owned helper, another ebb app, terminal process, launchd service and unknown owner explicitly. The bundled-helper service controls and progress/recovery presentation now exist; refine owner-specific version/update explanations and validate the live transition before release. Separate review preparation from commit; no silent loss of pending plans. Saved reviews, explicit discard and per-plan execution ownership now exist in 0.8.8 /254; approved external requests remain reachable and another live review still blocks handoff. Native popover/sheet return and detail Escape behavior were exercised with generated app/data. [Review lifecycle evidence](qa/native-review-lifecycle.md). Partial execution receipts, explicit unprocessed items and unsaved-history Finder recovery now exist in 0.8.9 /255; HTTP errors preserve completed results and consumed plans remain non-replayable. [Partial-cleanup evidence](qa/native-partial-cleanup.md). Durable review transfer and transport-loss receipt recovery remain open. Native progress/recovery belongs in the fixed context/status area; do not add scan-page layout jumps or generic modals for expected contention.

Verify retry, abort, timeout, failed candidate start, old/new process identity, stale responses, pending review, app quit and rollback with generated homes. Then inspect the native flow in active light/dark windows and keep the real Preview and installed daemon unchanged. Clean owned build intermediates after each completed verification wave.

## Wider goal remains active

This plan is one part of the requested UI/UX, native smoothness, memory/lifecycle, safety, performance and disk/app/system-maintenance work. App updates/slimming, optional removed-app watching, broader maintenance and distribution readiness still need separate evidence-based passes. No feature is to be removed merely to simplify the UI.

Native UI follow-up: 0.8.10 /256 addresses rapid native table reload/layout scroll restoration and records map callback/view release probes plus finite live memory observations. See [scroll lifecycle evidence](qa/native-scroll-lifecycle.md). Small-file listing and explicit browse/cleanup selection intent remain in [the active Browse coverage scope](NATIVE-BROWSE-COVERAGE.md). This does not close the broader memory, UI or functionality objective.
