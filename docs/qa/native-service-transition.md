# Native coordinated service changes — 0.8.7 / 253

Date: 2026-11-14. Branch: `feat/native-workspace`. Same checkout; no worktrees, installed-service migration or user-data cleanup. This is one completed implementation/fixture-verification wave inside the continuing native product work.

## Failures and resulting behavior

The original public restart path was exercised with an injected bootstrap refusal. `TestFailedBootstrapRestoresThePriorDefinition` failed because the new definition remained installed. Install/restart/uninstall now use one staged controller; a failed activation restores the original definition bytes, mode, wanted marker and launch/login state. A restore that also fails retains its private backup rather than allowing another replacement to overwrite it. `ebb daemon recover` retries that backup.

A repeated race run also exposed `TestRunServesAndRecordsItself`: discovery said the daemon was serving while `daemon.json` was still empty. Initial daemon identity/capability is now persisted before its serving goroutine starts; inability to write that status refuses startup. The readiness and status-write-failure tests passed ten consecutive runs under the race detector after the fix.

A pre-commit journal-write refusal now aborts preparation without restarting the live service. A loaded but Login Items-disabled job is temporarily enabled for rollback bootstrap, then its original disabled preference is restored, including on bootstrap/verification error.

## Implementation boundaries

- Updated engines advertise `service-transition-v1`. Work, completion callbacks, plan construction and approval hold shared access; one service controller holds exclusive access continuously through stop/start and rollback. Scan/search/execute/undo admission and saved results were verified independently.
- Candidate preflight checks a persistent regular executable, SHA-256, app-bundle signature where applicable, canonical release version/platform/capability and current configuration. Uninstall can proceed despite invalid configuration. The existing definition is copied byte-for-byte to a private backup; the replacement is staged separately and candidate/definition changes before commit are refused.
- Loaded jobs come from documented `launchctl list` property-list output, not the unstable diagnostic `print` format. Numeric and legacy string PIDs are handled. Kernel executable, UID and birth timestamp are checked; the birth identity is checked on both sides of the executable-path read.
- Serving targets require authenticated idle prepare/commit. Live pending reviews and older/unknown owners refuse the change. The controller unloads the job, awaits the exact old process and daemon lease, then bootstraps and verifies the intended replacement. It no longer uses `kickstart -k` for real restarts.
- HTTP routes return an accepted change and start a detached fixed helper with a continuously inherited transition descriptor. Dup/CLOEXEC is protected against concurrent forks. No request-controlled executable or command is accepted. Local master-token authentication remains required; paired pages cannot operate service controls.
- The private recovery definition is separate from public status. Interrupted progress becomes a failed/recoverable presentation only after the transition lock can be acquired. A malformed/non-private/symlink backup or incompatible owner refuses recovery without unloading it.
- Native actions launch this app's fixed bundled helper directly, not the disappearing HTTP endpoint. A bounded, cancellable handshake owns its child and temporary output files; the detached service controller survives it. Local progress reads are bounded to 64 KiB and retain the requested change identity. Reconnect happens when the serving PID changes. Failed launch attempts retain the prior recovery state.

## Validation

The final full Go run passed **447 root tests in 29 tested packages**; 4 packages have no tests and 3 opt-in root tests were skipped. The focused race run passed **218 root tests across state/sys/service/app/server/daemon/CLI**, with 1 opt-in root skipped. Go vet passed. There are 22 new Go root tests relative to 0.8.6 /252.

Release Swift tests passed **161 XCTest tests plus 4 Swift Testing tests (165 total)**, with no failures. Web validation passed **72 tests**, TypeScript typecheck, API generated-type consistency and production build. Strict ad hoc signatures passed for candidate and isolated QA packages.

The final exact packaged helper passed the native integration suite: authenticated connection, scan, findings, volumes/apps/history, charts/sources/packages/file details, reviewed Trash and undo, app-data-only removal, verified duplicates, live events and five concurrent native-launcher pairs. The separate packaged foreground-process handoff probe passed prepare/refusal/abort/retry, normal commit exit, replacement scan and pending-review refusal.

Service replacement uses injected launchctl/process fixtures. A real child-process fixture exercises the public detached launcher, fixed arguments, inherited descriptor, separate session, ongoing exclusion, journal ownership and release. A private real loopback HTTP fixture checks authentication, nonce bodies, changed discovery and refusal to follow redirects. **No real host launchd job was installed, restarted, unloaded or recovered.**

## Native visual observations

Isolated SampleDisk QA reported Engine 0.8.7. While only its transition lock was held, Scan showed “Updating background service · try again shortly” in the existing titlebar status, kept its saved result and opened no modal; releasing the lock allowed a successful full scan (323 fixture files).

The service card was inspected in Light and Dark at the 1200-point window width. Service actions were disabled in Demo. A held presentation fixture moved from restoring to failed/recovery without moving the following Web access card. Details opened only on click and its full explanation remained readable in the native popover. The restore action was present and disabled in Demo; it was not executed. These progress/failure checks used an explicitly staged public QA journal, not a real launchd failure. The fixture was removed, the original journal restored, Light restored and QA quit normally. Preview and the installed legacy daemon remained running.

One stale CUA window binding was recovered by normal QA quit/reopen. The QA process had remained alive and no new app crash report was present; this was not counted as evidence of an app crash or a UI correctness finding.

## Limits and next work

This is definition/launch-state recovery, not retained executable rollback after another installer has overwritten the old binary. It is not a crash/power-loss transaction for all files, a pending-review transfer between engines, or a migration of legacy engines. A dedicated macOS QA service/login is still needed for live KeepAlive, disabled-loaded jobs, interruption and recovery verification before release. Full app-artifact update/distribution/signing, abandoned-review UX and broader native product work remain open. No new scan-speed/FPS, zero-memory-leak or complete-security claim is made.

Owned SwiftPM intermediates are removed only after all builds/smokes finish. The exact allocation removed, packaged helper hash and preservation checks are recorded in [the machine-readable evidence](native-service-transition.json).
