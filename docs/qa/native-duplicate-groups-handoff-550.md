# Keep the open match when switching to Groups

In build **0.8.303 /549**, Compare could show the first visible match before a selection had been recorded. Switching to Groups left no row selected and disabled **Compare selected match**. Build **0.8.304 /550** carries the match displayed at the moment of the switch into the grouped outline. When the selected row already fits in the restored viewport, the reading position stays put. An offscreen row is revealed without expanding its group.

The handoff preserves the compared copy, keeper and review inclusion. If a filter has hidden the earlier selection, an explicit switch to Groups selects the match that Compare currently shows. Clearing the filter afterward keeps that choice. An empty projection or an obsolete result revision cannot transfer a selection.

## Verification

- Two native regressions exercise the filtered fallback, Return on the selected group, stale and empty requests, collapsed groups and scroll restoration. The 140-group fixture selects row 80 with both an offscreen and an already visible start position. It checks the exact keeper, comparator and skipped match. The focused run passed 45 XCTest cases.
- In the signed, isolated build, **Groups** selected Harbor North on first entry and **Compare selected match** returned directly to the exact North Delivery copy. Filtering for Harbor South while North was selected displayed South Delivery. Switching to Groups and back kept that exact copy. Clearing the filter returned all three matches and kept South open.
- The first foreground recording and two clean-launch replays passed all 22 steps. After each run, the seven fixture file hashes, saved scan and saved duplicate search matched. The helper had no active review or operation. The native keyboard test sent Return to the grouped outline; the foreground replays used the Compare button and typed the filter with the keyboard.
- The full Swift run passed 964 XCTest and 303 Swift Testing cases with seven opt-in skips. The packaged helper passed guarded PNG/PDF previews, exact keeper review, Trash and byte-for-byte Undo in its own fixture. Strict signature validation passed for the prepared app, and the prior 549 executable, helper and property-list hashes matched.

This checkpoint covers exact copies. The unrelated unexpected Scan details popover from build 547 and physical frame-pacing measurements remain open.
