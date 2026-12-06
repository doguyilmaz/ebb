# Completed restore outcomes — 0.8.21 / 267

Implemented in the existing `feat/native-workspace` checkout. This pass follows the History/connection work in build 266 and covers a specific restore correctness gap: the file has already returned to its original location, but appending its history receipt or saving the updated scan fails. It is ordinary correctness development within the continuing audit, not a completed vulnerability audit or a claim of reference-feature parity.

## Actual file outcome and follow-up

The clean layer returns the actual completed undo operation after its guarded move, including the original plan/path/bytes and a receipt error when needed. The old `Undo(...) error` entry point remains available. Identity checks and the no-overwrite move remain intact; any failure before the move returns no completed operation.

The app always attempts the restored-path scan refresh after a completed move, even when receipt append failed. It combines receipt and scan errors with an explicit `RestoreResult`. Plain CLI/error text also starts with the completed file outcome, including when only scan saving failed. Normal HTTP undo success remains **204**. A completed restore needing follow-up returns **500 / restore-incomplete** with the completed operation, `receiptSaved`, and an optional `scanError`. Pre-restore refusals remain ordinary errors. Existing generic clients still see a non-success response; updated clients can distinguish the completed file move from its failed follow-up.

When the append-only log cannot be written, a bounded **5,000-entry in-memory receipt cache** keeps the current helper process truthful. It merges by append anchors rather than wall-clock sorting, so equal/backward clocks do not reorder operations, newer saved operations stay ahead, and saved matching IDs are not duplicated. Repeated default Undo skips already restored items in that process. This cache does not survive restart and does not promise durable history or recovery after arbitrary log replacement. A later request may still fail if the log cannot be read at all. No fallback disk writes are introduced.

A saved receipt with a scan-save failure remains a saved receipt. The UI tells the user that totals need a new scan; it does not invent a successful saved scan. File movement is not rolled back merely because logging or saving failed.

## Native presentation and ownership

The native client accepts the follow-up result only when status/code and completed-operation ID, plan, path, byte count, action/result and error flags agree with the original request. Malformed, mismatched or refusal responses stay errors. The existing captured-client, cancellation and request-owned busy-state checks remain; a late result from an old connection cannot replace a newer notice or clear its busy state.

A compact **File restored · Review** action appears in the existing 36-point workspace footer. Its AppKit-backed SwiftUI popover explains the returned file, receipt failure and/or scan refresh failure, with Show file, conditional Scan again, and Done. A scan action is disabled while another operation is working. The technical failure is available as help rather than a long primary paragraph. Notices use a weak reference to their client object; another connection does not display the old notice and the notice cannot retain a disconnected client or outlive it as a reused memory-address identity. Removed-files history labels an unsaved undo receipt explicitly and receives the temporary receipt through the same operations API, so it no longer presents that operation as pending Put back during the helper session.

The web compatibility client handles the same result, retains confirmed restored IDs for the current endpoint and hides repeated Put back controls. It rejects a response that finishes after endpoint/credential replacement. The visible follow-up result is scoped to its endpoint; the normal API success contract is unchanged.

| Before | After | Why |
| --- | --- | --- |
| File moves back, then receipt append failure looks like the restore never happened | Completed operation plus explicit receipt failure | Describe the actual filesystem result |
| Receipt append failure skips working-tree refresh | Refresh is attempted after every completed restore | Avoid leaving an absent-file view when refresh can succeed |
| Scan save failure has no machine-readable completed outcome | Saved receipt and scan error are reported separately | Keep file outcome and displayed totals truthful |
| Unsaved undo disappears from this helper's operation history | Bounded process-memory receipt merged in append order | Keep repeat Undo and current history consistent |
| Follow-up risks becoming another inserted status card | Existing fixed footer action and compact native popover | Preserve the content frame and reading position |
| Late attention can be mistaken for the current connection's result | Original-operation validation and client-owned notice | Keep asynchronous feedback tied to its operation |

## Evidence and review

[Machine-readable record](native-restore-outcomes.json) contains counts, geometry, final artifact hashes and cleanup. Two baseline test functions failed with **three assertions**: real owner-write denial restored exact file bytes, but returned no structured completed operation and left the working scan missing the returned file. The same tests pass after the change. These tests and packaged smoke checks use disposable homes/files, not user cleanup targets. Owner-permission tests skip UID 0 and Windows, where the chosen permission fixture cannot enforce the same failure; they executed without those skips on this macOS user.

The initial full Go run passed. A later full rerun exposed an existing native-journal integration assumption: `creation-29` found the new folder correctly but failed because it used a full scan after 1.09 seconds. The exact native stream failure reason was not recorded. Source inspection shows an intentional one-second interactive delivery budget and deterministic tests already require full fallback when the boundary is unconfirmed. The repeated integration tests now retain every new-file/review/count assertion, require each request to attempt its change check, report incremental/full counts, and require the series to actually exercise the incremental path. They no longer require macOS to acknowledge every one of 30 requests inside that budget. Production scan behavior and timeouts are unchanged. The failing run is retained separately rather than replaced by a success log. Three repeated focused runs exercised **180 real immediate scans, all incremental**, while the scripted unconfirmed-boundary and bounded-recovery fallback controls each passed three repetitions. This is a functional observation, not an all-host latency guarantee.

The final full Go suite passes after that test correction. Eight new Go functions cover the actual permission failure, working-tree refresh, saved receipt plus scan-save failure, consecutive unsaved restores, append order across clock changes, bounded cache eviction/rebasing, duplicate receipt suppression, and the HTTP payload/history result. The final native release run passes **213 XCTest + 100 Swift Testing functions**, including eleven new native functions. Transport controls reject mismatched/contradictory payloads, preserve legacy empty 204 success, and cover saved receipt plus scan failure. Store controls cover refresh, client-owned notices and late replies. All **78 web tests**, 241 expectations, type checking and production build pass.

Fourteen nonvisible AppKit/SwiftUI component renders cover receipt, scan, both errors, a long mixed-script path and disabled scan action in light/dark, plus full-workspace normal/notice states. Popovers are 390 points wide and 241–291 points high in these fixtures. At 1200×740, the cleanup native scroll frame remains **(88, 177, 420, 462)** both with and without the footer notice in both appearances. This is a component geometry invariant, not a live transition/FPS measurement. Retained examples: [receipt](native-restore-receipt-light.png), [both failures](native-restore-both-dark.png), [long location](native-restore-long-light.png), [busy](native-restore-busy-dark.png), [light workspace](native-restore-workspace-light.png), [dark workspace](native-restore-workspace-dark.png).

Validation recovery: the server's generic error writer initially discarded the structured restore payload; the new HTTP regression exposed it, and the supported payload case was added. The first Swift test compile needed explicit `EbbCore.Operation` qualification and awaiting results before test assertions. These were implementation/test corrections, separate from the two product-baseline failures.

## Remaining boundaries

Computer use returned **“Sky Computer Use native pipe startup failed”** and **“The browser access host is unavailable”**. No external UI was driven with shell events or AppleScript. Live popover placement/dismissal, actual menus, keyboard/screen-reader traversal, trackpad inertia and perceived motion remain pending. Component images and ownership checks do not prove whole-app zero leaks or complete product safety.

Removed-files presentation still needs its broader redesign and pagination beyond the latest 500 operations. This pass preserves features and focuses on truthful restore outcomes. The installed legacy daemon and comparison apps remain separate; an atomic real-service upgrade/rollback flow, remaining reference capabilities and App Store distribution remain open.

The exact final 0.8.21 / 267 helper passed packaged native integration, including actual receipt/scan-save failures with exact-byte restore, and the separate engine handoff checks. Candidate and closed private QA copy pass strict signatures; the preserved installer hash is unchanged. The QA app was not launched. Hashes are in the machine-readable record.

After all owned jobs and executables were terminal, `macos/.build` and both completed render directories were removed (**495.0 MiB of allocated tree data**). Six small review images and text evidence logs remain. Comparison apps, the installed daemon and the preserved private QA fixture were kept.
