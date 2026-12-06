# Independent folder review, Trash and restore

Source: `3e317dd`, with initial journal catch-up correction `218077d`. This is verified engine/API work, **not a packaged native UI feature**. Prepared 0.8.86 /332 remains unchanged. Native folder intake, owned search presentation, comparison/review integration and live verification are next.

## Reviewed removal

A local owner can now submit a completed independent folder search ID and exactly one keeper per selected match. The engine derives the extras from its private, unexpired content result; request paths, display JSON and arbitrary stamps cannot create this authority. The result time, selected copies, namespace ancestry, file identity/version and selected keepers are checked at review and again before execution. Each individual action checks its target, keeper and live search ownership again.

Plans require explicit approval and use Trash. Existing protected-location, same-volume, own-state, file-version and Trash/receipt safeguards remain in force. A removed sibling changing its directory timestamps does not invalidate the next legitimate extra: namespace identity and each remaining file are independently verified. Changed files, changed ancestry, expired/cancelled results and modified cleanup configuration are refused. The private review never falls back to a generic disk-scan plan when its proof retires.

Only the selected pairs and parent proofs are retained by a review. Reviews have a combined 64 MiB proof-admission estimate and expire no later than their search result; this is not a process-RSS guarantee. Discard, expiry, shutdown and terminal execution release their private proof. A terminal or partial removal attempt retires the source result so it cannot continue presenting removed copies as current. Completed operations retain Trash receipts and support the normal Undo path, including a partial attempt whose keeper changes between extras. No saved disk scan is required or created. An existing compatible disk view is refreshed after an actual removal.

`folderSearch` in `POST /api/v1/plans` selects this protocol. Capability: `independent-folder-duplicate-removal-v1`. Paired clients cannot create, read, approve or execute these private reviews. Search progress remains local-owner-only; execution uses the existing operation event/history behavior. No new claim of private execution-event isolation is made.

## Startup journal correctness

The first full Go validation exposed an existing real failure: an immediate scan missed a newly created directory and published the previous tree with `Incremental:true`, `Changed:0` and an unchanged event ID. Three hundred isolated creation trials passed, but concurrent full-package runs reproduced the omission. A focused pass alone would have concealed it.

Temporary fixture-only traces showed that the first stream delivered `HistoryDone` and its live marker, but no event for the new directory. Three subsequent replays from the **same original cursor** each delivered the missing directory. An extra flush and canonicalizing `/var` to `/private/var` did not fix the failure; those experiments and diagnostic logging were removed.

The live stream now remains active while an additional initial history replay catches up from the original cursor after the first confirmed marker. Both streams feed the consumer serially; the one-shot replay stops before the first successful flush returns. Later flushes reuse the live stream and do not repeat catch-up. Cancellation/deadline failure does not authorize an incremental update, and both streams are drained before their callback handles are released.

`FullHistory` also retains the history chunk overlapping the saved cursor. A real native regression failed without that flag and passed with it; the app retains those paths without moving its cursor backward. This flag alone did **not** resolve the observed startup omission. The behavior is documented in the macOS SDK's `FSEvents.h`; see also [Apple's stream flags](https://developer.apple.com/documentation/coreservices/1455376-fseventstreamcreateflags?language=objc) and [persistent-event guidance](https://developer.apple.com/library/archive/documentation/Darwin/Conceptual/FSEvents_ProgGuide/UsingtheFSEventsFramework/UsingtheFSEventsFramework.html). FSEvents is still advisory, not a filesystem snapshot or replacement for per-file removal checks.

## Verification

- Final `go test -json ./... -count=1`: **29 tested packages passed, 664 top-level tests / 980 including subtests passed, zero failures**. Six optional native probe/benchmark functions skipped; four packages have no tests. An earlier complete run after the catch-up correction also passed.
- Both final immediate-creation series found the new folder in all 30 trials: 30 incremental cold replays and 30 incremental live-watch scans. No test assertion was relaxed and neither series was forced into full scans.
- Race checks passed for folder/private-review/app-inspection flows in app/dupes/server and native event delivery. Complete fsevents and clean race suites also passed after the final cancellation test. `go vet ./...` passed.
- Native tests cover overlapping history, retained lower-ID paths, drop recovery, one-time catch-up, subsequent live changes, serial callbacks, cancellation during catch-up, marker cleanup and existing cancelled-flush recovery.
- Owned temporary-file tests cover keeper/extra edits with restored mtime, parent substitution, changed protection, foreign search/result/keeper selections, mixed generic requests, cancelled/expired/discarded reviews, single-use execution, multi-extra removal, partial refusal and byte-for-byte restoration. HTTP tests verify local ownership, approval, exact retained copy, stale-result refusal and Undo. Actual user files were not removed.
- The common planner uses one verified folder as its guard scope; the private proof still admits only exact derived extras. A 16-file/15-extra planning benchmark reduced allocations from about **2.90 MB / 29,193 allocations** to **1.81 MB / 18,528 allocations**. Timings overlapped and included an outlier; no latency-speedup or whole-app-memory claim is made.
- SHA-256 verification found all 350 files in the retained distribution manifest unchanged. No Swift build, new `.app`, worktree or dependency installation was produced for this checkpoint.

Commands use the installed Go 1.26.11 toolchain, `GOTOOLCHAIN=local` and `GOMAXPROCS=2`. Machine-readable results and log fingerprints are in [the evidence record](native-independent-folder-removal.json).

## Remaining scope

The native app still needs an independent-folder choice that works before any disk scan, clear discovery/content progress, stale/expired/cancelled result ownership, comparison and review routing, and accessibility/live UI checks. Files below the private inventory's 1 MiB threshold, references outside the selected folder, cloud/external-location policies and perceptual similarity remain separate unfinished requirements. Product-wide premium design, reference parity, physical smoothness and full memory-leak assessment are not established by these engine tests.
