# Keep a pending Clean up review tied to its originating selection

In **0.8.516 /762**, the app checked the selected findings and the inspected item before requesting a review. A response could still open an earlier plan after the user cleared the selection, left the workspace, returned to an inspector, or received a new findings read.

In **0.8.517 /763**, that same draft must still be current when the helper answers. The checked selection spans all visible filters. An inspector review follows its own item, workspace visit, filter scope and findings read. Returning to a previously visited inspector starts a new presentation.

When the draft changes, the app retires the earlier review and requests its discard using the original connection. If discard fails, the returned review ID stays out of the local review queue for the remainder of the app session. The helper still controls expiry and removal of its stored review.

## Verification

- The 762 fixture reproduced late review presentation in six cases, including clearing the selection with a legacy helper and a failed discard. A complementary control established that filtering the list preserves the checked draft.
- 82 focused XCTest cases and 48 Swift Testing cases passed, covering Clean up, Browse and app review presentation, and shared review queue ownership. The retirement checks record the exact discard request and reject the old plan even if the next list read still includes it after a failed discard.
- The signed 763 desktop ran against a sandboxed copy of the packaged helper through a loopback relay. The relay held the first successful prepare response while the helper held one review for the chosen directory. **Clear** emptied the selection. When the relay released the older response, the app did not open a confirmation sheet and the helper's queue became empty. Selecting the same directory again produced a fresh review for the exact path. **Discard review** returned to the still-checked selection. No operation was recorded, and two fixture files plus both saved scan files retained their fingerprints after shutdown.
- Strict, deep local signature verification and all seven packaged-helper scan, location, duplicate and review smoke checks passed.
- The full Swift run completed 1,191 XCTest cases with seven opt-in skips and 364 Swift Testing cases across 65 suites, with zero failures. Fresh Go runs passed in `internal/clean`, `internal/app` and `internal/server`.

The fixture exercises same-session discard failure. Cross-launch recovery of an unavailable helper and physical frame timing remain outside this checkpoint.

[Verification results](../../dist/native/Comparisons/762-763/verification.json).
