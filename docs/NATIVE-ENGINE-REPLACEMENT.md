# Native engine replacement — implementation plan

Current checkpoint: 2026-11-14, `0.8.5` / `250`, `feat/native-workspace`. This remains unfinished work within the broader native product goal. No worktrees, installed-service migration or user-data cleanup.

## Completed building blocks

- Engine process identity/reconnect and capability checks.
- Cooperative shutdown closes heavy-operation admission and joins HTTP handlers, work callbacks and watchers.
- A shared nonblocking operation lease serializes updated heavy writers; each work owner refreshes the saved base.
- Idle prepare/abort/commit checks this engine's pending reviews under the admission mutex, holds that shared lease for at most 30 seconds, and stops the owning foreground/daemon server normally after acknowledgement.
- Regression and packaged foreground-process evidence is recorded in [shared operation ownership](qa/native-shared-operation-ownership.md) and [idle handoff](qa/native-idle-engine-handoff.md).

## Next: one engine owns discovery and bootstrap

Reproduce simultaneous launches on different ports with the same generated home, including token creation and a delayed old-owner discovery cleanup. Then put the engine's whole serving lifetime, token bootstrap and discovery publication/removal under one owner. A losing launch must leave the winner's token/record intact. Hold ownership until all handlers, callbacks and watcher work finish; acquire it before advertising the replacement. Preserve compatibility with the current native launcher. An old engine that lacks the contract must be treated separately, never assumed idle from a prior status poll.

## Service definition transaction

Preflight the candidate helper identity, path, signature, compatibility and service definition before preparing the running engine. Stage the intended definition without changing the active job. After a valid idle reservation, coordinate launchd KeepAlive and cooperative commit, await the exact old process's exit, activate the staged definition and verify the intended replacement identity and capabilities. Retain the prior definition for rollback on failure. If verification fails, show actionable recovery and preserve results. Migrate the raw `kickstart -k`/bootout restart routes to the new owner, rather than assuming the idle API alone makes those commands safe.

Use injected launchctl/process fixtures first. Do not replace the currently installed legacy `0.1.6` service during overnight development.

## Native update and review lifecycle

Model owned helper, another ebb app, terminal process, launchd service and unknown owner explicitly. Present the connected version and concrete action only when a supported transition is available. Separate review preparation from commit; no silent loss of pending plans. Add explicit discard for an abandoned local review, with execution ownership so a sheet dismiss cannot erase a running plan. Preserve agent/other-client reviews and show a route back to them. Native progress/recovery belongs in the fixed context/status area; do not add scan-page layout jumps or generic modals for expected contention.

Verify retry, abort, timeout, failed candidate start, old/new process identity, stale responses, pending review, app quit and rollback with generated homes. Then inspect the native flow in active light/dark windows and keep the real Preview and installed daemon unchanged. Clean owned build intermediates after each completed verification wave.

## Wider goal remains active

This plan is one part of the requested UI/UX, native smoothness, memory/lifecycle, safety, performance and disk/app/system-maintenance work. App updates/slimming, optional removed-app watching, broader maintenance and distribution readiness still need separate evidence-based passes. No feature is to be removed merely to simplify the UI.
