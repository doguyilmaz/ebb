# Duplicate result focus and scoped review

Candidate **0.8.72 / 318**; main implementation `269b6cb`, final native-row refinement `aff20a4`, branch `feat/native-redesign`. Prepared comparison path: `dist/native-refined/Prepared/0.8.72-318/ebb Refined.app`.

Release build and strict/deep ad-hoc signature verification passed. Normal277 and comparison315/316/317 retained their executable/helper/plist fingerprints and valid signatures. The normal app and closed isolated QA copy were not replaced or launched. [Machine-readable evidence](native-duplicate-result-focus.json) records hashes, test stages, timing scope and identity-checked cleanup of owned build/render intermediates; comparison apps and reusable debug/SDK cache remain.

This checkpoint improves the existing exact-duplicate workflow. It does not implement perceptual similarity, standalone arbitrary-file search or unscanned-location support, and does not establish final design acceptance.

## Behavior and design

The previous Compare search narrowed its file list, while the global review button still included every result. The new shared result projection drives the list, totals and review request together. A filtered view says how many of the total matches it contains and offers **Review filtered matches**. No-match views cannot silently fall back to reviewing all results. Resetting filters restores the all-results workflow.

All, Images, PDFs and Other are filename-based presentation filters. An exact group remains intact when its identical copies have different extensions; it can appear under more than one type. Type labels never establish content identity or authorize deletion. Search matches any copy's name/location. Compare and Groups share these choices, and changing filters preserves keep/comparison preferences.

Results can be ordered by extra space, name or copy count. The native match list uses type-specific symbols and three short lines for name, containing folder and copy-count/extra-space information. This preserves visible location context when several distinct matches have the same filename and size. A keeper change updates the estimate and pins the open match even if its space ranking changes. Reordering preserves the native list's top-item anchor where it still exists; selection remains tied to group identity.

The adjacent pane headings use the same top inset and header height. The two comparison previews retain equal geometry. Result controls live with the native match list in Compare, and in one compact row above the retained Groups view.

**Review match…** is next to the selected comparison and reviews only that match. The ordinary footer reviews all currently filtered groups. Both construct the existing result-time/keep-path request; no arbitrary removal-path request or new capability bypass was added. The engine remains responsible for deriving targets, checking result/stamps and presenting review before any approved operation.

## Verification scope

The broad optimized release run passed **795 functions** (560 XCTest + 235 Swift Testing), with two optional skips, before the final cache/header/cell refinements. The final cache and equal-header revision passed **35 release tests**. After retaining folder context in the native row, **36 final focused tests** passed. Logs: `/tmp/ebb-duplicates-324-release-full.log`, `/tmp/ebb-duplicates-324-release-final-geometry.log`, `/tmp/ebb-duplicates-324-final-cell.log`. The two optional broad-suite skips remain the authored signed universal fixture and separately invoked owned-helper integration fixture.

The optimized 2,000-group projection medians were **4.34 ms** by extra space, **12.01 ms** by name and **4.20 ms** by copy count (15 runs/order). The warm projection test performed 1,000 accesses in **0.524 ms total**, with one initial build and no rebuilds. That measures cache access for the same immutable result; it does not measure native presentation, typing latency or FPS.

- Focused native tests cover filtering mixed-extension groups, case-insensitive names, order, preserved choices, exact subset requests, empty/unknown group IDs, native selection/scroll anchors and paired preview/viewport stability.
- The core subset API only considers groups in the presented result. An empty or unknown subset produces no keep paths, never all groups.
- A new Go planner fixture creates two exact groups, edits an unselected group's file and checks that a one-group review contains only that selected group's extra copies. Planning does not touch either group; an empty selection is refused. The entire `internal/clean` test package passed.
- Existing verified-removal tests retain changed-keeper/target refusal, legacy-capability rejection and engine-derived targets. This work did not execute cleanup on user data.
- A render test originally compared the native document height across different row counts. Pixel inspection showed a stationary pane; the assertion now compares the actual enclosing scroll viewport. The same test still requires the filtered rows, visible scope label and aligned paired content.
- The final shared-heading pass exposed a real two-point deficit for the third copy row in the taller layout. Both pane headers were sized to the same 24 points, retaining title alignment and the original full-row visibility requirement. The row-fit assertion was not relaxed.
- Filtering is computed once for the page and passed to the comparison workspace. Filename/sort keys are prepared once per projection, not inside each comparison. A deterministic shuffled fixture measures 2,000 two-copy groups across all three orders. These are CPU projection measurements, not physical frame-rate or end-to-end typing measurements.
- One page-owned projection cache avoids sorting again for selection, comparison-copy and progress-only updates. It compares the actual result, filter, order and keeper choices; same-time changed group contents invalidate it. It retains only the current projection, clears when no result exists and leaves with the page. It is not an unbounded catalogue or a filesystem cache.

## Fixture renders

![Filtered comparison](images/duplicates324-duplicate-filter-light.png)

![Long identical names retain distinct folder context](images/duplicates324-duplicates-1292-dark.png)

![Retained Groups view with the same filter](images/duplicates324-duplicate-filter-groups-dark.png)

These are mounted native fixture renders. The deliberately unstamped fixture files offer no preview and the disconnected/legacy capability state disables review; this is not a capture of user files or proof of a live packaged interaction. The paired-preview loading/page behavior remains covered by the existing guarded preview tests.

## Live verification remains pending

Native capture again failed on Finder with `Computer Use server error -10005: cgWindowNotFound`. Mounted AppKit/SwiftUI fixture tests and renders are not represented as packaged-app interaction. Replay type/search/reset, sort, one-match review, filtered review, keeper changes and Compare/Groups switching in the isolated app when native access returns. No real removal is needed for that replay.

The prior Apps/helper, multi-page PDF, Storage and Browse live journeys remain pending. Overall premium composition/branding, reference coverage, duplicate similarity/arbitrary scope, cloud/external safety, physical responsiveness and leak assessment remain open.
