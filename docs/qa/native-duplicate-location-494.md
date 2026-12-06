# Distinguish locations in Compare

November 25, 2026. Prepared app **0.8.248 /494**.

| Before | After | Why |
| --- | --- | --- |
| Same-named copies with common final folders could show the same tail at narrow widths. | Compare starts with the folder where the paired paths diverge. The shared final folder joins it when there is room. | The location that distinguishes the kept and compared files stays close to the decision. |
| Exact paths were visible through hover, Finder, or the enlarged file-only comparison. | Each pane has a Location action that shows and copies its full recorded path in a compact macOS sheet. The action is available with an image or PDF preview open. | Both paths are reachable without leaving the current comparison. |

## Verification

- The caption regression uses two same-named files with a common two-directory tail. At 190 points it displays the differing folder. At 460 points it shows both the differing and final folders. The exact tooltip and the ordinary relative location for a different comparison remain verified.
- A 1,064 × 454 AppKit mount verifies aligned Location actions in both appearances, the correct labels after switching keepers and a stable copies viewport. The pasteboard test checks the exact string on a private board.
- The production Swift workspace and the signed helper loaded two actual PNG previews for the three-copy fixture. Both Location actions exposed the expected paths in the compact view. The expanded right-hand pane exposed its own full path. Choosing Approved B opened a review containing exactly Approved A and Approved C. Discard kept the original result and files.
- The first anchored designs either extended outside the window or sent Escape to the location view and enlarged comparison during the same key event. In the shipped sheet, the full path and Copy location fit in the visible surface. One Escape returns to the enlarged comparison. A second Escape restores the copies list. In the final live run, the 1.5× comparison preview also returned directly to the copies list on Escape. The kept path and exact two-path review were verified again. All three fixture file hashes and the saved scan ID match.
- The full Swift run reported 910 XCTest cases with seven opt-in skips and zero failures. All 283 Swift Testing cases passed. The signed helper passed the isolated native integration smoke. Build 493’s metadata, desktop executable and helper hashes matched.

Broad/reference first-frame drawing and physical interaction timing remain open.
