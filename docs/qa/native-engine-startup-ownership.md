# Engine startup ownership — 0.8.6 / 252

Date: 2026-11-14. Same `feat/native-workspace` checkout, no worktree. Local package: `dist/native-refined/ebb Refined.app`.

## Reproduced failures

Three new generated-home regressions failed against the pre-change `870833d` behavior:

- Two `Serve` calls accepted the same state directory on different ephemeral ports.
- 32 simultaneous first-time `LoadOrCreateToken` calls returned 32 distinct tokens.
- A second `serveHere` failing to bind removed the first running engine's discovery record through its unconditional cleanup.

The new native concurrency probe also failed against the unchanged pre-fix Swift runtime and the packaged `0.8.5` / `250` helper. One child exited with an address-in-use startup error while two native launchers were opening the same generated home. This proves the local startup race; no installed-service or real-user incident is claimed.

## Ownership change

`engine.lock` reserves the whole serving lifetime before bootstrap. An `EngineOwner` creates or reuses the local API token under that lease, publishes the actual bound port and a random instance identifier, and removes only its matching discovery record before releasing ownership. A failed publication returns an error before readiness is advertised and closes the listener. CLI and daemon callers retain ownership until HTTP work, operation completion callbacks and their watcher have returned. Unconditional caller-side discovery removal is gone.

Valid saved tokens are immediately reused. Token-only callers contending with initial bootstrap wait up to two seconds for the atomic save. They never generate a different token underneath a live owner, including when its token file has disappeared. A dead discovery record can be replaced without rotating an existing valid token. A live legacy record still prevents takeover; no legacy engine is signaled.

A separate `daemon.lock` also owns waiting-daemon status. A losing second daemon cannot clear the first daemon's metadata. If a foreground engine claims startup before publishing its record, the daemon stays waiting instead of rewriting state or repeatedly exiting. Health advertises `engine-owner-v1`. CLI startup contention uses temporary exit status `75`.

Native readiness now requires a discovery PID and port matching the actual child before treating an answering endpoint as owned. It rechecks the record after health. If another validated engine wins, the launcher connects to it within the startup deadline, stops only its losing child and records reused ownership. Exit `75`, or `serve` discovering the winner and exiting `0`, can wait for the winner's record without launching another helper. That contender lookup excludes the child PID, so a dead record replaced between reads cannot make the launcher stop its own child as though it were a foreign winner. Existing process/loopback/token validation remains in place.

## Verification

Eleven new Go root tests cover shared-state/different-port ownership, 32-way token bootstrap, held callback drain, foreign-record preservation, failed discovery publication and reuse, token preservation during reservation, refusal to rotate a missing token under an owner, dead-record replacement, losing CLI startup preserving discovery, temporary exit status and exclusive waiting-daemon status. All **425 Go root tests** pass across 29 tested packages; four packages have no tests, and three opt-in comparisons are skipped. Focused race checks pass **170 root tests** across six packages, with one opt-in comparison skipped. `go vet ./...` passes.

All **155 release Swift tests** pass, including two new PID/port validity and ownership regressions. The exact packaged native integration smoke additionally runs **five pairs of concurrent `EngineLauncher` instances**: three pairs use the same port, two use different ports; two start with no discovery record and three with a dead record. Every pair produces one owned helper and one reused connection. Both clients authenticate, the owner reconnects without losing ownership, quitting the reused launcher leaves the owner answering, and normal owner shutdown removes its record. Generated homes are removed after their helpers stop.

The packaged handoff process smoke also passes prepare/refusal, abort and scan retry, commit/normal process exit, discovery removal, replacement-process scan and pending-review preservation. Candidate and isolated QA bundles pass strict signature verification. Native GUI QA connects to Engine `0.8.6`, retains Light appearance and quits normally; no QA executable remains. Preview and the installed service remain running. This GUI check covers ordinary launch/version/idle quit; concurrency uses the native runtime/process fixtures above. No host scan, cleanup, maintenance reset or service replacement runs.

Web source did not change, so the web suite was not repeated. After verification, owned `macos/.build` intermediates were removed: **387,260,416 allocated bytes (about 369.3 MiB)** measured with `du -sk`. Final and meaningful comparison packages are preserved. [Machine-readable record](native-engine-startup-ownership.json).

## Limits and next work

These advisory leases coordinate updated servers and daemons. Legacy processes do not participate; their existing live discovery/liveness check prevents ordinary takeover, but this is not a new universal process-authentication guarantee. The lease does not serialize every configuration/history write or make paired snapshot readers transactional.

Automatic executable/service-definition swap, launchd KeepAlive coordination, rollback, migration of raw restart paths and native update/review-discard/recovery UX remain unfinished. The installed legacy `0.1.6` service was left untouched. No new scan-speed, frame-rate, zero-memory-leak or complete-security claim is made. Follow-up: [engine replacement plan](../NATIVE-ENGINE-REPLACEMENT.md).
