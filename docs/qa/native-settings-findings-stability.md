# Connections: late findings and error feedback

November 16, 2026. Source work after build 338; not yet a prepared release or live-GUI acceptance.

The previous Connections view conditionally inserted its entire ignored-findings card after a nonempty response. A subsequent read error also inserted an error paragraph and Retry button below that card. This source structure did not reserve their layout footprint.

The revised view always presents a compact, fixed-height ignored-findings summary. Loading, disconnected, empty, populated and failed reads have explicit text. A bounded Review popover retains all hidden suggestions and their Show again actions; it explains that showing a suggestion does not remove files. Long lists scroll inside the popover. Reading/rendering never invokes the restore callback.

Read failures now use the existing fixed service-status summary and Details popover; Retry has a reserved position in the existing action row. The full error remains available without appending an unbounded paragraph to the page. Service operations, filesystem policy and removal authority are unchanged.

Six focused XCTest functions passed in `/tmp/ebb-settings-339-final.log`: the new same-host findings transition, existing access/disk inventory cards, three first-service-response cases and all Settings pages at both supported test sizes/appearances. The new transition covers loading → populated (40 findings) → empty → failed → disconnected at 326/522-point column widths in light/dark appearance. The following-content anchor and fitted footprint remain stationary.

The first component run could not recognize the footer because the isolated fixture did not supply the real page background. Matching the production ink/paper environment resolved that fixture issue. The subsequent full-page test exposed actual overflow: 513-point content in a 496-point viewport at 1112 × 704. Removing unnecessary internal summary spacing and using 16-point inter-card spacing reduced content height to 495 points. Final tests passed without weakening the viewport assertion. The 720 × 740 case also fits (532-point viewport).

Actual AppKit renders were inspected for the full light Connections page and narrow dark populated summary. [Full page](native-settings-findings-light.png), [narrow populated summary](native-settings-findings-dark.png).

Further validation after `078061b`:

- `/tmp/ebb-settings-review-tests.log`: the same-host summary check and new bounded review-content test passed. Eighty very long titles remain inside the 460 × 320-point panel, without horizontal overflow; the native scroll viewport reaches the final suggestion and its Show again action in both appearances. The review content is now its own focused SwiftUI type shared by the real popover and the test.
- `/tmp/ebb-settings-error-verified.log`: an injected URLSession transport holds `/web` until the service has loaded, then returns 503. Retry and Details appear, the full host footprint and both native access/disk viewports stay unchanged, the ignored-findings/disks anchors stay put, and no write request is made. This exercises the production asynchronous read path without touching a real service.
- The initial error-test OCR assertion matched the body phrase “Web access couldn’t be read” instead of the header. It was replaced with comparison of the actual native scroll-view rectangles; the other heading and fitted-size assertions remain.

Prepared **0.8.93 /339** from `e8307ac`. Release build and strict signature checks passed; the closed isolated QA app was updated without changing its environment. All 65 earlier comparison applications /325 files retain their exact file sets and hashes. [Package evidence](native-build-339.json).

Live native QA in the SampleDisk sandbox verified: zero hidden suggestions; hiding the existing node_modules suggestion through Cleanup; one hidden suggestion in Settings; opening Review; mouse activation of Show again; immediate empty summary/panel; Escape dismissal; returning to Cleanup with the original 7 categories /11 items and unchanged saved scan time. No file-removal review or real service change was performed.

Two live findings remain open: the fixed 320-point review is unnecessarily tall for a single suggestion; Space on the accessibility-reported focused Show again button closed the panel without changing the count. Mouse activation subsequently succeeded. Do not infer a confirmed keyboard implementation defect or successful keyboard support from this one automation sequence; reproduce with explicit window/focus ownership and fix as needed. These prevent full interaction/design acceptance, while the mouse flow and bounded long-list tests are verified.

The completed owned Swift scratch was removed after compiler/test-owner and open-file checks; package/evidence and earlier apps were retained. All seven parent workstreams remain open.

## Compact review and keyboard follow-up

A second live check on build 339 used explicit Tab traversal before Space. The native accessibility focus stayed on Show again, Space restored the owned suggestion, the summary changed to zero and Escape dismissed the panel. The earlier one-shot key attempt is not classified as a confirmed product defect; this observed keyboard route is now verified.

The next source revision sets the panel height once when Review opens: 152 points for one suggestion, increasing to a bounded 312 points for longer lists. The captured height stays fixed while suggestions are restored, preventing an open popover from shrinking under the pointer. The existing long-list viewport and full 460-point reading width remain.

`/tmp/ebb-settings-340-verified.log`: four focused XCTest functions passed, covering summary states, long-list bounds, compact long-name/empty-result geometry in both appearances, and the held connection-failure path. The first compact test queried a detached old scroll object after replacing its host root; it now preserves the mounting frame and compares the current mounted viewport. No tolerance was loosened. The [compact light render](native-settings-review-compact.png) was visually inspected.

This sizing refinement is source-tested but not yet packaged/live-verified. Latest comparison app remains 0.8.93 /339; `/private/tmp/ebb-settings-340-build` is retained for the immediate packaging step. No build/test process is still running. The broader design and all other remaining workstreams stay open.

## Package 340

Prepared **0.8.94 /340**, source `20f42a6`, passed release compilation and strict signature verification. All 66 prior comparison apps /330 files retain exact file sets and hashes. [Package/preservation/cleanup record](native-build-340.json).

Live verification was attempted before and after compilation. Bundle-ID and full-path native selection returned `cgWindowNotFound`; the QA app remained listed as running. Its 339 bundle was not overwritten or terminated through an unrelated process mechanism. Therefore the compact panel is packaged and mounted-test verified, but its live placement remains unverified. The earlier 339 mouse and explicit Tab/Space flows remain valid evidence for that earlier package only.

The finished owned 340 scratch was removed after compiler/test-owner and open-file checks. Prepared versions, renders and test logs are retained. Continue other independent work while native capture is unavailable; this is not a blocker for the entire goal.
