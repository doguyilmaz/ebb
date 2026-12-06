# Exact-copy review from Compare, build 628

The comparison copy has its own review checkbox on engines that support individual copy selection. It can stay in place without changing the keeper, the current comparison or the other copies in the match. The same draft appears in All copies and Groups. The keeper label, Keep this, Location and Finder actions stay available.

When a match is skipped, Compare marks the match as skipped and shows no available copy review. Its rows stop displaying a recoverable-space estimate. An individually retained copy shows **Stays in place** where the estimate was. The checkbox keeps the same **Review copy** label when checked or cleared.

The checkbox edits the same per-copy draft used by the outline. A skipped match or an earlier search result rejects changes from a previously displayed checkbox. Review and approval still go through the existing exact-copy plan.

The reference layout test caught a 3.5-point heading mismatch in build 626. Build 627 restores the existing heading geometry in the earlier-engine layout. Its rendered comparison also exposed ambiguous wording on the cleared checkbox. Build 628 puts the outcome in the caption. Both earlier packages remain available for comparison.

## Verification

- Mounted AppKit tests use long Turkish and Japanese paths, light and dark appearances, and 952-point compact and 760-point enlarged comparisons. They check the readable checkbox and retained-copy caption, the fixed Keep this and Location positions, and the native outline viewport. Skipping a match hides the estimate in Compare and Groups. A detached control cannot edit a skipped match or a replacement search result.
- The signed 628 helper passes five bound-scan checks. The native store fixture uses the new comparison binding to leave one extra PNG and PDF in place. The final review keeps both originals and both excluded copies. It moves only the two selected extra copies in the owned fixture, and Undo restores the exact bytes. The outside directory also retains its bytes.
- The 628 bundle passes strict deep signature verification. The executable, helper and metadata hashes match the recorded copies for 625, 626 and 627.
- The full serial run passed 1,052 XCTest and 325 Swift Testing cases with zero failures. Seven opt-in XCTest cases were skipped in that run. The separate packaged PNG/PDF test exercises the opt-in folder-store case.

The controlled comparison tests exercise the AppKit render and its review binding. Foreground pointer input and frame pacing remain separate verification work.
