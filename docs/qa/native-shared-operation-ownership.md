# Shared heavy-operation ownership — 0.8.4 / 249

Date: 2026-11-14. Current checkout `feat/native-workspace`; no worktree. Local package: `dist/native-refined/ebb Refined.app`.

## Reproduced failures

Two independent App instances accepted overlapping scans of the same generated home. A held progress callback made that admission race deterministic. The regression failed against `05f09c6` before the lease and now refuses the second writer, then accepts a retry after the first releases it.

A second fixture cached the same starting tree in two App instances. The first removed a cache; the second removed an installer. Replaying the prior `plans.go` from `05f09c6` through a Go build overlay in the current harness put the already removed cache back into the saved tree. This is a prior cleanup-file replay, not a full old-binary comparison. The fixed test reads the final disk snapshot and confirms that neither removed path returns.

Native build 248 also showed a generic “Could not finish” alert when a separate QA fixture process held the operation lease. This is an expected busy response, so build 249 presents it in the existing scan-status area instead.

## Change

The six heavy entry points acquire a nonblocking advisory lock in the common state directory after the existing in-process admission checks. Their returned ownership closure includes completion callbacks and the shutdown wait group. A normal close or process exit releases the OS lock; the file stays in place so future owners use the same filesystem object. macOS/Linux opening refuses symlinks, special files, multiple hard links, wrong ownership and group/world permission bits. Unsupported platforms fail explicitly.

A work owner refreshes its saved base before incremental scanning, duplicate search, cleanup or restore. It publishes that refreshed cache before notifying subscribers. Full scans do not need the old base. Missing/unreadable incremental bases fall back to a full scan; a failed operation retains the last coherent cached result. Ordinary reads within the owning App keep that result instead of loading half of its own publication.

The API advertises `shared-heavy-operations-v1` and returns HTTP `409` / `operation-busy` when another cooperating process owns the work. Scheduled checks treat it as contention. Native Scan recognizes that exact status/code, keeps results and selections, resets the pending command and displays concise retry guidance in the fixed upper location control. Detailed explanation appears only when the control is opened. Other conflicts still report their actual error. A retry or newly observed scan clears the notice.

## Verification

Eight new Go root tests cover independent writers, sequential cleanup bases and notification order, callback lifetime, failed acquisition/retry, coherent-cache retention, process-exit lock release, hostile/special lock paths, and the HTTP capability/refusal. All **402 Go root tests** pass across 29 tested packages; four packages have no tests. Three opt-in comparison tests were skipped. Focused race checks pass **147 root tests** across state/app/server/daemon/CLI/MCP, with one opt-in comparison skipped. `go vet ./...` passes.

All **153 release Swift tests** pass, including three new transport regressions for busy refusal preserving results/selection, successful retry, and an unrelated conflict still surfacing as an error. The exact packaged helper passes native integration smoke, including scan/query, approval refusal, Trash/undo, selective app-data cleanup and verified duplicate cleanup. Candidate and QA bundles pass strict signature verification. Web sources did not change, so the web suite was not repeated.

Live native QA used the separate sandbox app and a process holding only that fixture’s lease. Refused Scan kept the 318-file result and existing layout, without a modal. Its optional details explained why and how to retry. Active light/dark windows showed a readable single-line header. After release, the same Scan control completed a new full fixture scan at 10:15:26 with 320 files, cleared the notice and displayed its completion acknowledgement. Light appearance was restored. The app quit normally; no QA executable remained, and Preview stayed running. No host scan, host cleanup, maintenance reset or service replacement ran.

[Machine-readable record](native-shared-operation-ownership.json).

## Limits and next work

This serializes heavy writers that implement the new lease. It does not constrain the installed legacy `0.1.6` engine, add a cross-process reader transaction for `last.json` plus `last.tree`, or serialize every configuration/notes/history/plan write. There is no measured scan-speed or frame-rate claim.

Atomic engine handoff, ownership of pending plans, service-definition swap/rollback and the reviewed native update flow remain open. The installed service was left unchanged. This is a bounded correctness and UX improvement, not complete security or a universal leak-free guarantee.

After verification, owned `macos/.build` intermediates were removed: 387,018,752 allocated bytes (about 369.1 MiB, measured with `du -sk`). The final package and meaningful comparison apps remain available.
