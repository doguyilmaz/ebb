# Cooperative engine shutdown — 0.8.3 / 247

Date: 2026-11-14. Work stays in `feat/native-workspace`, with no worktree. Local package: `dist/native-refined/ebb Refined.app`.

## Reproduced failure

`daemon.Run` launched `server.Serve` in a goroutine and returned immediately when its context ended. The HTTP server already had a graceful-drain implementation, but the daemon owner did not await it. The CLI's bundled daemon wrapper exits the process when `daemon.Run` returns, so that early return could end an operation before its completion and journal writes.

The failing-before fixture used a private generated home and ephemeral loopback server. A fake command held one admitted cleanup item in progress without executing any external tool. Canceling the daemon returned `nil` before that item was released and logged. The same fixture passes after the owner waits for server drain. It proves the lifetime ordering; it does not claim that a real user's file was lost or that physical directory-removal timing was measured.

## Change

An App shutdown gate shares the mutex used to admit scans, duplicate searches, cleanup and restore. Operation registration happens under that same gate. Shutdown is idempotent, closes new admission and waits for accepted operations through persistence and completion callbacks. Owned background scans/searches are canceled. A background operation that registers its cancellation function after the gate closes immediately cancels that new context as well.

HTTP serving derives an owned context, cancels active requests, closes admission, waits for HTTP handlers and then the admitted background work. New heavy operations receive HTTP `503` / `engine-stopping`. Cleanup retains its existing current-item completion/journal behavior. The daemon awaits its serving goroutine; both daemon and foreground/native-owned serving paths cancel and join their watcher routine. Watch also waits for its current native event stream, and a closing app cannot start a new watcher.

This permanent gate belongs to process shutdown. It is not a resume switch or a cross-process state-file lock. Lifecycle owners wait outside operation callbacks.

## Verification

Seven new root tests cover held HTTP cleanup completion/logging, HTTP server waiting for a background callback, shared/idempotent shutdown, rejection of six operation entry points, a late-registered duplicate-search cancellation context, error-path registration release and the explicit closing-engine HTTP response. The existing in-flight request shutdown regression remains in the suite.

All **394 Go root tests** pass across 28 tested packages; five packages have no tests. Three opt-in native comparison tests were skipped. Focused race checks pass **134 root tests** across app/server/daemon/CLI, with one opt-in comparison skipped. `go vet ./...` passes. Counts exclude subtest inflation.

The final packaged helper passed native integration smoke, including local HTTP scan/search/metadata, approval, Trash/undo, app-data-only cleanup and verified duplicate cleanup fixtures. Candidate and separate QA bundles passed strict signature verification. Native QA reported Engine `0.8.3`, retained Light appearance and quit normally. Process inspection confirmed no remaining executable under the owned QA bundle. Preview remained running. That GUI quit was idle; active-operation drain is covered by the engine fixtures above. No real user scan, cleanup, maintenance or service replacement ran.

No Swift or web source changed, so their complete suites were not repeated. [Machine-readable record](native-engine-shutdown.json).

## Remaining handoff work

The installed legacy `0.1.6` engine has no atomic handoff protocol and remains untouched. Raw forced restart paths, cross-process operation ownership, pending-plan ownership, service-definition swap/recovery and a reviewed native update flow still need implementation. This cooperative shutdown correction is a prerequisite for that work. External `SIGKILL`, OS-enforced termination deadlines and power loss are outside its guarantees. It does not establish a universally leak-free lifetime or complete security.
