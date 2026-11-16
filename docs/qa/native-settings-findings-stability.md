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

Actual popover opening, keyboard navigation, Show again through the native GUI and release/live GUI verification remain pending. Latest prepared package stays 0.8.92 /338. The reusable owned scratch `/private/tmp/ebb-settings-339-build` is retained for packaging; no background build/test remains active. All seven parent workstreams remain open.
