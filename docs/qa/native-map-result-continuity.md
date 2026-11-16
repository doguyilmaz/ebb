# Map readout and duplicate refresh continuity

Source `1606129`, November 16, 2026. Focused verification, not whole-product design, frame-time or security acceptance.

## Confirmed change

Browse now has a fixed-height native readout below Rings, Blocks and Columns, including expanded charts. Pointer/keyboard focus and linked contents rows show the item name, parent location, current size mode and share of the displayed folder. Long names truncate in the allocated space and retain their full path as a tooltip. Aggregate regions remain labelled as summaries; they do not acquire individual-file authority.

The readout receives the existing native hover publications. It does not publish observable SwiftUI state for each pointer movement, navigate, change cleanup selection or rebuild chart geometry. Weak receivers and explicit dismantling are retained.

The Duplicates page previously keyed its entire view to the result timestamp. An owned 40-group fixture reproduced replacement of the native table/scroll view and loss of its 800-point scroll position on an ordinary completed refresh. The timestamp key was removed; only switching between broad and reference-file presentation recreates the comparison workspace. Ordinary refresh keeps the native list and scroll position, while the existing result-change handler still clears keeper choices and previews.

## Evidence

- Baseline `/tmp/ebb-browse-continuity-before.log`: the continuity test failed both native identity assertions and the expected 800-point scroll position (actual zero).
- `/tmp/ebb-browse-338-final-tests.log`: 37 XCTest functions and five Swift Testing functions passed. Scope includes caption lifetime/context retirement, native chart/row linkage, pending folder geometry, duplicate refresh, broad/reference transitions, enlarged comparison, metadata and result filters.
- `/tmp/ebb-caption-render-tests.log`: four caption functions passed after adding mounted long-name rendering. The added case covers three chart modes, two appearances and 1112/1292 × 704-point workspaces. Caption/map frames remain fixed and label regions do not overlap.
- Twelve actual NSHostingView/AppKit renders retained in `/tmp/ebb-map338-renders`. The minimum-width light Blocks and dark Columns renders were inspected visually.
- The existing 250-node layout budget test passed in the initial run (20 Sunburst/Treemap pairs, approximately 20 ms per pair). This is layout work, not an end-to-end frame-rate measurement.
- Existing duplicate filtering measurement: 2,000 groups, median 48.7 ms by space, 60.5 ms by name, 16.3 ms by copy count; 1,000 cache reads took 2.08 ms with one build on this run. These are local test measurements, not universal latency guarantees.

## Still open

The separate first-frame duplicate painting concern is not closed by scroll-retention or settled-render tests. Whole-app frame time, live pointer response and the full screen/state matrix remain in `../NATIVE-REMAINING.md`.

An earlier live-QA attempt returned `Computer Use server error -10005: cgWindowNotFound`. After host resource pressure subsided, the native control surface recovered. The QA app was closed through its own Quit command, updated to verified build 338 and reopened. Columns rendered with the fixed readout; Blocks folder selection and Command-Up returned the correct parent. Duplicates retained the selected PDF match across Search again and expanded comparison remained inside the workspace. [Package evidence](native-build-338.md). Pointer hover and physical frame timing were not measured; ordinary refresh is not proof of reverse reference/general first-frame rendering.
