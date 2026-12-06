# Idle engine handoff protocol — 0.8.5 / 250

Date: 2026-11-14. Same `feat/native-workspace` checkout, no worktree. Final local package: `dist/native-refined/ebb Refined.app`.

## Problem and scope

The prior shutdown gate refused heavy operations but still accepted a new cleanup plan or approval. A generated-home regression failed against `99d9e11`: both calls succeeded after `BeginShutdown`. Plans now check admission before doing work and again before registration, so a plan that was reading a large snapshot when handoff began cannot register afterward. Approval uses the same gate.

This wave implements the idle engine's preparation, abort and cooperative-stop protocol. It does not finish the service updater or expose a native update action yet.

## Protocol

Health advertises `idle-engine-handoff-v1`. Only the machine's master token may call these endpoints; paired browser tokens are refused.

| Request | Behavior |
| --- | --- |
| `POST /api/v1/engine/handoff/prepare` | Under the App mutex, refuse active work and every live, unexecuted review owned by this App; acquire the shared heavy-operation lease and return a random ticket plus expiry |
| `POST /api/v1/engine/handoff/abort` with a JSON ticket | Release that reservation and reopen admission; return `204` |
| `POST /api/v1/engine/handoff/commit` with a JSON ticket | Permanently close admission atomically, flush a `202` stopping acknowledgement, then drain and stop the owned HTTP server |

The reservation lasts 30 seconds. An owned timer releases an abandoned lease even if nobody sends another request. Expired or wrong tickets return `410` / `handoff-expired` and cannot release a newer reservation. Tickets stay in JSON bodies, never URLs. Completed results remain readable while prepared. Active callbacks count as work even after their ordinary running flag clears. Busy preparation returns `409` / `operation-busy`; a pending review returns `409` / `pending-reviews`; a prepared engine refuses heavy work, new reviews and approval with `409` / `engine-handoff`.

Commit uses the existing cooperative shutdown drain. The serving loop now has an owned stop request instead of requiring an outside signal. The daemon owner recognizes an intentional successful serving completion, joins its watcher and returns normally. No external process is signaled by the API, and no executable or launchd definition is changed.

## Evidence

Twelve new Go root tests cover mutation/read admission, explicit abort and cross-App lease release, all review sources and approval states, expired/executed reviews, a late plan registering across preparation, automatic expiry without another App request, stale/wrong tickets, callback ownership, permanent commit, HTTP response/listener termination, preserved native review and daemon-owner exit without outside cancellation. The existing protected-route matrix now also checks missing/wrong tokens and paired-token refusal for all three endpoints.

Final verification passes **414 Go root tests** across 29 tested packages (four packages have no tests; three opt-in comparisons skipped), **159 focused race root tests** across six packages (one opt-in comparison skipped), and `go vet ./...`. An initial test harness expected `200` for the established nil-response `204` convention; that expectation was corrected. An initial race command used a nonexistent package abbreviation; the final run used `internal/mcpserver`. These were verification-harness corrections, not product defects.

The exact final packaged helper passes the existing native integration smoke. The new [packaged-process handoff smoke](../../scripts/native-handoff-smoke.py) uses only a fresh generated sandbox home and two owned foreground `serve` processes. It verifies prepare/refusal, readable retained results, wrong-ticket refusal, abort/full-scan retry, commit acknowledgement, exit status zero, discovery-record cleanup, a replacement process scanning the same fixture, and a pending native review blocking handoff while remaining readable. The fixture file bytes remain identical. No force kill, host cleanup or launchd operation runs.

Strict candidate and isolated QA signatures pass. The native QA app connected to Engine `0.8.5`, retained Light appearance and quit normally; no QA executable remained, and Preview stayed running. That GUI check was ordinary startup/version/idle exit. Actual handoff used the process fixtures above. Swift and web source did not change from build 249, so their full suites were not repeated; the prior 153-test release Swift run remains the latest full native suite.

After verification, owned `macos/.build` intermediates were removed: **144,318,464 allocated bytes (about 137.6 MiB)** measured with `du -sk`. Meaningful comparison apps and the final package remain available. [Machine-readable record](native-idle-engine-handoff.json).

## Remaining work and limits

The protocol checks this App's plans. Independent App instances can retain their own in-memory reviews. Canceling a native sheet currently leaves its engine plan until expiry, so that review conservatively blocks preparation; a deliberate review/discard lifecycle is needed before presenting update UX.

Engine-lifetime ownership and the discovery record/token bootstrap still need a shared transaction. Service definition staging, launchd KeepAlive coordination, process-death verification, rollback and the reviewed native update/recovery flow remain open. The existing raw service restart paths have not been migrated to this protocol. The installed legacy `0.1.6` service was left untouched and cannot negotiate it. The packaged process smoke starts its replacement only after the old process exits; it does not prove a whole automatic service swap.

This adds neither a two-file snapshot reader transaction nor universal metadata serialization. There is no new scan-speed, frame-rate, leak-free or complete-security claim. Follow-up plan: [native engine replacement](../NATIVE-ENGINE-REPLACEMENT.md).
