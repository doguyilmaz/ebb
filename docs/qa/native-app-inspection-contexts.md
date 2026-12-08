# Private application inspection, review and execution

Unshipped work after `b5e737b` on `feat/native-workspace`, in the existing checkout. The prepared application remains **0.8.34 /280**. The running normal application, Preview, private QA installation and installed service were preserved. No direct-inspection capability is advertised yet; the visible Apps screen still uses its existing scan-backed flow.

This connects the live catalogue and related-file discovery to owned measurements, local HTTP jobs, explicit cleanup review, fresh execution checks, Trash receipts and undo. Swift wire models/client calls are included; visible native intake/inspection integration remains the next step.

## Behavior and limits

An inspection measures exact app/data targets through the native selected-location walker, grouped by immediate parent. Different physical scopes retain separate trees rather than merging device/inode accounting. Displayed and mapped coordinates must identify the same object. Synced, mounted, offline, partial or unreadable targets remain unavailable with unknown sizes. Shared/uncertain data and a folder enclosing the selected application are kept. Unknown byte values are omitted; a measured zero remains a valid measurement.

Private evidence binds live bundle/catalogue/related membership, original/resolved provenance and effective home/state/scan-root/protection configuration. A plan selects exact measured target paths, never an arbitrary descendant/prefix grant. It always requires explicit approval and expires no later than its inspection. Review retains a slim recipe/provenance proof without measurement arenas. Execute freshly measures only the selection, checks sizes, identities, eligibility and current configuration, then uses the existing guard/Trash/history executor. Folder measurement is not a recursive content checksum or atomic filesystem snapshot.

The job owns the existing heavy-operation lease. Cancellation drains work before another operation can start; cancellation can overtake start using the client's preassigned random ID. Request cancellation before admission also refuses start. Shutdown waits through final publication/callbacks. Waiting HTTP requests observe terminal publication after work-lease release. Job work has a two-minute deadline, cached contexts expire after five minutes, at most three measured contexts are retained, and timers release idle contexts/review proofs. Cache admission uses conservative retained-allocation estimates: 64 MiB per context, 128 MiB in total and 64 MiB for review proofs. These are **not peak RSS/transient-memory bounds**; directory enumeration still has the existing walker's transient behavior.

The new catalogue/start/wait/cancel routes and inspection plans are restricted to the local owner token. Paired clients cannot read, approve or execute these plans, even if a request labels its source as MCP. Private plans are hidden from shared pending reviews. A released/expired private proof cannot fall back to ordinary scan execution. A compatible existing disk snapshot may refresh after cleanup; this feature never creates a disk scan merely to authorize app maintenance. A completed receipt is preserved if later disk-view refresh fails.

Current blanket Apple-app policy and executable-name running checks are deliberately unchanged in this batch. Selected-bundle process ownership and built-in versus downloaded Apple-app policy must be addressed before enabling the direct feature. Broader entitlements/group-container ownership, live UI interaction, FPS and whole-app leak/security audits are not claimed here.

## Verification

The frozen final Go sources passed all **29 tested packages**, `go vet ./...`, and a focused **six-package race run** (app/apps/clean/server/walk/tree). Fifteen new Go regression functions cover private membership/provenance, no-scan removal/reset/undo, live protection and identity changes, cancellation/draining/overtaking start, shared work ownership, expiry/cache limits, released-proof fallback refusal, local-only HTTP ownership and completed receipts with failed follow-up. Destructive fixtures are exclusively test-owned sandbox files, with rename-to-Trash and restore; no real application/user-data cleanup ran.

Swift compiled successfully and passed **524 tests** (311 XCTest + 213 Swift Testing), including three new wire/selection/timeout tests. The original streamed output was truncated; a deliberate `--skip-build` verification preserved complete output in `/tmp/ebb-native-286-swift-tests.log`. Web generated types passed **80 tests /274 assertions** and typecheck. No production bundle, application package, fresh live visual verification or native performance benchmark was produced in this batch.

| Before | After in the new API/client boundary | Why |
| --- | --- | --- |
| App removal needs a global scan | Private bounded-life exact-target measurements and review | Prepare app maintenance independently of the disk view |
| Unknown size can resemble an empty item | Optional measurement, selectable only when measured and eligible | Preserve the distinction between unknown and zero |
| A lost start acknowledgement can leave work behind | Client-known ID, preemptive cancellation and drain | Keep ownership during fast selection/reconnection changes |
| Private review can outlive its measured cache | Slim expiring proof and fresh selected measurement | Release arenas while requiring current execution evidence |

Completed owned race-cache cleanup, with recorded directory identity checks, is in [the JSON evidence](native-app-inspection-contexts.json). The owned Swift build directory is retained temporarily for the immediately following native UI work; it will be cleaned after its dependent jobs finish. No worktree or global cache cleanup was used.
