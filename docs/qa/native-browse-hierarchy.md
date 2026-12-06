# Browse contents and hierarchy checkpoint

Candidate: **0.8.71 / 317**. Source: `3cabba8` on `feat/native-redesign`.

Prepared app: `dist/native-refined/Prepared/0.8.71-317/ebb Refined.app`. Release build and strict/deep ad-hoc signature verification passed. Normal277 and comparison314/315/316 retained their executable/helper/plist fingerprints and valid signatures. Machine-readable hashes, test totals and owned-intermediate cleanup are in [native-browse-hierarchy.json](native-browse-hierarchy.json). The normal app and isolated QA copy were not replaced or launched.

This is a focused readability/navigation improvement, not acceptance of the overall design language. The stronger product-wide composition, branding and native motion work remains open.

## Changes

- Contents has a consistent 370-point pane, a readable filename line, secondary file-count/share information and right-aligned size values. Long names truncate in the middle; full paths remain available in help.
- Native sorting offers largest size, name and file count. Original chart palette slots and path/kind/node identity survive sorting and filtering; selection remains bound to the exact path. Summary rows still navigate to real folder contents and cannot become removal targets.
- The visible Up action and Command-Up shortcut are present in the normal and expanded chart. The deep-path ellipsis now exposes all hidden ancestors through a native menu, instead of being a dead-end visual marker.
- Ancestor construction handles root slashes, trailing slashes and literal Unicode/#/% names. Relative, sibling-prefix and lexically escaping paths do not produce breadcrumb targets. This is presentation validation, not a new filesystem authorization boundary.

The side list operates on the existing chart slice requested with `maxNodes=250`; it does not sort an entire filesystem inventory. No filesystem reads, removal authority or service-control behavior were added. The existing native hover route avoids SwiftUI state publication; sorting does not rebuild chart geometry in the mounted regression matrix. These checks do not establish physical frame rate or whole-app leak freedom.

## Verification

- Full native suite: **554 XCTest passes + 235 Swift Testing passes = 789 passes**, zero failures. Two optional tests skipped: authored signed universal fixture and the separately invoked owned-helper removal integration fixture. Log: `/tmp/ebb-browse-323-full.log`.
- Eight focused XCTest functions passed for ordering/identity, breadcrumbs, list layout, linked hover and pending navigation; one additional deep-hierarchy layout function passed across 12 variants.
- Deep hierarchy matrix: Rings/Blocks/Columns × widths 1112/1292 × light/dark. Mounted native renders require visible navigation labels, three separated rows inside the list pane, no chart/list overlap and aligned size right edges.
- Linked interaction matrix retains color/path correspondence after reordering, selection, chart frame and geometry-build count. This exercises native view callbacks in a fixture, not a physical mouse or trackpad.
- Six selected fixture renders were inspected and retained. They are not screenshots of the packaged app running on user data.

## Visual evidence

![Long names and deep path, Blocks](images/browse323-browse-deep-Treemap-1112-light.png)

![Deep path, Columns in dark appearance](images/browse323-browse-deep-Icicle-1112-dark.png)

![Deep path, Rings at wider width](images/browse323-browse-deep-Sunburst-1292-light.png)

Other inspected evidence: `images/browse323-explore-contents-light.png`, `images/browse323-linked-map-Treemap-allocated-light-idle.png`, `images/browse323-linked-map-Icicle-unique-dark-row.png`.

## Live verification still required

Computer Use failed on Finder with `Computer Use server error -10005: cgWindowNotFound`. No packaged-app menu or keyboard behavior is claimed as live verified. Replay sorting-menu selection, hidden-ancestor navigation and Command-Up from list/search/expanded chart when native capture recovers. Previous Apps → Helpers, PDF page/keeper navigation and Storage linked-list/expansion live checks remain pending. The isolated QA copy stays closed at315.

Broader remaining work includes stronger premium composition/branding, reference functionality and ownership gaps, duplicate similarity and arbitrary scope, cloud/external disconnection safety, and measured physical performance/memory behavior. Prior requirements are not narrowed by this checkpoint.
