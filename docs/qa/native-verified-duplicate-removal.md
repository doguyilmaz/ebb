# Verified duplicate review — 0.7.8 / 237

Validated locally on 2026-11-14, on `feat/native-workspace` in the existing checkout. This is a focused correctness and product review, not a complete independent security audit. No reference application code was imported or executed.

## Confirmed problems and changes

The previous digest routine accepted the file it opened without checking its type, candidate size or identity across the content read. A bounded replay of that exact routine failed the new wrong-size, replacement-leaf-symlink and FIFO tests. The production source was restored immediately after the replay. Hashing now opens without following the leaf symlink or waiting for a FIFO writer, requires a regular file of the expected size, bounds full reads and checks descriptor/path metadata afterward. Sample and full passes must refer to the same file version. Saved groups retain the full SHA-256 digest and engine-owned file stamps.

Duplicate review previously submitted ordinary removal paths. It now submits the shown search time and exactly one kept path per selected group. The engine derives the extra copies from its own saved result, checks every copy and rejects old/mismatched results with `409 duplicates-changed`. These plans always require approval and use Trash. Execution rechecks both the target and the kept copy. A missing or edited keeper protects the remaining extras. Ordinary regular files also retain their reviewed metadata, so a same-inode edit after review is refused.

Native and web duplicate actions use this typed request. Older results require a fresh search; native removal is disabled against an engine without the advertised capability. There is no path-only duplicate fallback. Native stale-result recovery uses a short, fixed-height inline message and the existing **Search again** action. HTTP status/code remain available to programmatic callers without appearing in the ordinary human error description.

## Native visual review found an additional selection defect

Build 236 exposed a real mismatch after searching again: AppKit could continue displaying the previous **Keep** while the review request used the newly reset choice. No GUI cleanup was executed. Clicking the displayed Keep again made the plan correct, isolating stale presentation state rather than server derivation.

A regression test reproduced this before the fix, with both visible Keep controls in the wrong state after clearing choices. The outline coordinator now observes the shared choice value directly, uses the incoming `@Published` value and initializes Keep state before creating replacement rows. The subscription holds the coordinator weakly. No delayed refresh or extra scheduling was added.

Final build 237 GUI checks in the separate QA app/home/port verified:

- Choose Movies as Keep, search again: the visible default returns to Desktop; review lists only Movies.
- Choose Movies explicitly: review lists only `Desktop/old/trip copy.mov`.
- Both reviews show one Trash item, an unchecked confirmation and a disabled execution button; both were canceled.
- Edit then restore the owned extra file, keeping its inode, size, bytes and modification time: its changed ctime causes review refusal. The short inline message appears, review disables and no modal opens.
- Search again restores readiness. The QA app exits; the user's Preview remains running. Fixture bytes and mtime were restored before clicking review.

Screenshots establish the layout and readable recovery text in the observed window. Its title controls were inactive; this pass does not claim active-color, frame-rate or animation measurements.

## Automated checks

- Complete Go suite, focused `dupes/clean/app/server` race checks, Go vet and generated API consistency passed.
- Wrong-size/symlink/FIFO hashing, same-size edits with restored mtime, saved proof, sample/full object replacement, stale target/keeper, missing keeper, ambiguous/mixed/legacy selection and regular-file edits after review are covered.
- The actual API verifies approval, stale-result 409, execution refusal, fresh search, Trash and exact-byte undo in disposable files.
- All **116** release Swift tests passed, including legacy capability refusal, typed request encoding, stale-result recovery and the failing-before Keep regression.
- All **72** web tests (216 assertions), TypeScript typecheck and web build passed. This pass does not claim browser visual QA.
- The final packaged helper passed the native integration smoke, including changed-keeper refusal and fresh verified duplicate Trash/undo. Both candidate and QA package passed strict signature verification.

The helper SHA-256 is `99de2fa4238f7ee535ceb5854b5866e61a8e1f4736730752f28259b029f38ea3`. [Machine-readable observations](native-verified-duplicate-removal.json) record the final checkpoint.

## Boundaries and remaining work

Cleanup compares metadata with an earlier stable content read; it does not hash every file again at execution, lock other writers or create a filesystem snapshot. Another process can change data after a final check. Directory contents are not recursively frozen, and generic manual path review remains available. Unsupported platforms without verifiable change-time evidence cannot advertise a verified result.

The installed `0.1.6` service and Preview were left untouched. New typed duplicate removal, like selective app removal, needs the updated engine. Atomic service upgrade/handoff remains separate product work. This wave establishes the named fixture outcomes, not exhaustive safety, leak-free lifetime, reference-feature parity or App Store readiness.
