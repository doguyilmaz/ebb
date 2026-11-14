# Native cleanup review lifecycle — 0.8.8 / 254

Date: 2026-11-14. Same `feat/native-workspace` checkout; no worktrees or installed-service changes.

## Reproduced gaps

The pre-change API returned 404 for the new review queue probe. A local UI review could be dismissed and remain in memory until its ten-minute expiry while offering no route back to it. Approved requests from another client were also absent from the old approval-only pending list even though they could still block engine handoff.

Live native QA of the first implementation exposed two additional issues that direct store tests could not prove away: Escape from a Details popover closed the whole review, and a saved-review click closed its SwiftUI popover without opening the sheet. The pending sheet only appeared later during hosting-view teardown. The queue now uses an AppKit NSPopover delegate close callback, and the sheet owns its one detail selection and Escape handling. No timer or delayed second presentation is used.

## Before / after review

| Before | After | Why |
| --- | --- | --- |
| Dismissing a local review leaves an invisible plan | Review later keeps it reachable from Reviews | The person can return without reconstructing the selection |
| Pending menu labels contain only byte counts | Subject, item count, size, source and execution state | Similar requests can be distinguished |
| Approval hides a still-unexecuted client request | Approved requests remain visible until executed, expired or explicitly discarded | Approval is not completion |
| Discard has no lifecycle contract | Machine-token-only discard refuses running/completed plans under the execution mutex | A dismissal cannot erase executor ownership |
| 10–12 pt result metadata and a variable oversized sheet | Readable 13–15 pt rows, clear file names, exact-path Details and a bounded sheet | Long paths remain inspectable without dominating every row |
| A tiny automatic Refresh focus ring dominates the popover | Text Refresh and visible custom keyboard focus | Pointer use stays quiet while keyboard location remains visible |
| Review notifications reload the current file page | Review queue refresh only | Approval/discard need not rebuild the app/file view |
| Page-specific health requests duplicate the new connection check | Connection-scoped capabilities; fresh preflight before critical plan requests | Avoid repeated queries without reusing a previous connection's capabilities |

## Behavior and ownership

`review-lifecycle-v1` adds a local-token review queue, fresh per-review lookup and explicit discard. The existing `/plans` approval queue remains compatible. Source labels are presentation metadata, not authorization. The local user must still approve the shown actions; unknown/client sources remain approval-only in native presentation. The engine rechecks files and permissions before execution.

Execution claims `running` under the same mutex as discard and approval. Running plans survive expiry pruning, remain visible as running and cannot be approved/discarded. Finished execution cannot be erased through discard. Removing one review changes no files or other client's request. Handoff is still refused while another live unexecuted review remains.

The native sheet keeps its initial size through approval, progress, errors and results. Its initial height follows the plan's item count, capped at 640 points; small reviews avoid the large-plan blank area. File names and actions lead, with full selectable locations available through Details. Critical warnings, blocked reasons, hints and exact tool commands remain visible. Review later, Escape and explicit discard preserve the underlying cleanup selections. Discard is capability-gated on older engines.

## Verification scope

Final counts, artifact identity, native observations and cleanup allocation are recorded in [the machine-readable evidence](native-review-lifecycle.json). Backend coverage includes local/approved queue visibility, isolated discard, file preservation, live executor refusal, expiry/pruning, handoff refusal and master/paired-token boundaries. Swift tests cover queue/store behavior, unknown/running state refusal, legacy gating, timestamp parsing and avoiding file-page reload on review events. The packaged native smoke exercises the actual helper and EbbClient review/discard API as well as existing cleanup/undo, duplicate and engine-ownership flows.

## Final packaged observations

The final 0.8.8 /254 helper passed both packaged native integration and handoff smoke checks. Candidate and QA-copy bundles passed strict signature verification, and their helper bytes match the SHA-256 in the evidence record. The final UI copy was observed with the singular “1 item” queue label, inward Details popover, visible custom focus, working resume after native popover closure and the completed-result subtitle. The one-item review remained 820 × 450 points through its result.

The QA installer was moved to Trash and restored through the native interface. All 7,340,032 bytes match the original SHA-256; the queue is empty and the QA app quit normally. A separate 205-item app/data review reached its final long Unicode path and was explicitly discarded while preserving the selections and all fixture apps. No real application or document was removed.

Validation passed: 451 Go root tests, 222 focused race root tests, Go vet, generated API consistency, 161 XCTest cases plus 11 Swift Testing functions, and 72 web tests with typecheck and production build. Parameterized Swift functions contain six argument cases across two functions. One initial host FSEvents integration run took the safe full-scan fallback; its unconditional incremental expectation failed. The exact test passed ten consecutive repeats and the final full/race suites passed. No scanner change is claimed for that timing sensitivity.

After every build and smoke process completed and the QA app closed, `macos/.build` was removed, reclaiming 400.2 MiB of allocated build intermediates. Final/comparison packages, user data and unrelated untracked work were preserved.

## Limits

Reviews live in the current engine's memory and expire after ten minutes. This is not durable review transfer across an engine shutdown, nor automatic execution/withdrawal of another client's request. Large-plan QA is a 205-item generated app/data fixture, not an unlimited-scale or frame-rate benchmark. No real application, user document, installed daemon or Preview package is removed. Overall native UX, feature parity, distribution, live launchd validation and memory/performance work remain active.
