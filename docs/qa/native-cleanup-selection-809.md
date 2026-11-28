# See the scope before checking cleanup items

Build **0.8.563 / 809** replaces the Clean up Options menu with a native **Select…** panel. **Items shown** adds only eligible items in the current view. **All app-generated items** adds eligible app-generated items across filters. Both counts describe new checks. The second choice names the count outside the current filter when the list is current. The panel calls out proposed permanent deletion, cleanup tools and other actions before the choice is applied.

Both choices add to the existing draft. The panel retains **Show ignored** and offers to clear the entire cleanup selection when there are checked items. Ignored, fully protected and guidance-only findings are ineligible. A pending path search leaves the visible-items choice unavailable. Applying either choice still requires an active workspace, matching connection and filter scope, and current findings. The subsequent review determines the exact locations and actions eligible for confirmation.

## Compare 808 and 809

Open **Clean up**, then search for an item while other app-generated findings remain outside the search. Compare **Options** in 808 with **Select…** in 809. In 809, check the visible item and reopen the panel. The visible choice is exhausted and the app-generated choice shows the additions across filters. **Show selected** reveals the entire checked draft and **Review selected…** opens the exact review.

[Foreground captures](../../dist/native/Comparisons/808-809/comparison.html) · [Verification data](../../dist/native/Comparisons/808-809/native-checks.json)

## Verification

The focused run passed 50 XCTest cases and 49 Swift Testing cases. The new mixed fixture counts only newly checked and eligible findings, including filtered-out and permanent proposals. The mounted renders check the panel’s text, alignment and clear action in both appearances. The 1000-point held-review regression preserves the left and right insets and native outline frame during preparation and cancellation.

The signed build ran in the foreground at 1380 × 900 in light appearance and 1200 × 792 in dark appearance. Opening the panel by pointer leaves the first choice without an automatic focus ring. Tab moves focus to the other choice and draws the ebb focus indicator in both appearances. The three sandbox findings are checked through the two scopes. Selection alone creates no review. The later review contains exactly two Trash actions and one permanent proposal, awaits approval, and can be discarded back to the same checked set. Clearing the checks and toggling **Show ignored** leave the review queue and operation history empty. The workspace keeps its window bounds throughout. File inodes, content digests, modification times and both saved scan files match at exit.

Both prepared bundles passed strict signature verification. Seven packaged-helper checks passed against the matching 809 helper, including bound scan and rescan, exact mixed review, discard, and changed-location handling. The check uses local fixture files. It covers keyboard focus in the selection panel on the tested macOS version. Spoken VoiceOver, the existing review sheet’s first-focus treatment, physical frame pacing and earlier system versions remain outside this verification.
