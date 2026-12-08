# Browse hierarchy and readable names

November 17, 2026. Sources `f2ce09b` and `943a005`, prepared 0.8.125 /371. All seven parent workstreams remain open.

## Finding and design

Live369 on the independent owned SampleDisk showed Blocks nesting several equally saturated blue wrappers around its two applications. Columns similarly used large, equally weighted parent and child surfaces. The sizes were faithful to this fixture, but containment was hard to distinguish. Existing long-name component renders also cut the Contents entry to a few fragments and kept large column titles on one line despite available space.

Blocks and Columns now distinguish quiet, tinted parent surfaces from terminal areas carrying their branch color. Geometry, original sibling palette slots, paths and hit regions are unchanged. The color still maps to the same Contents row. Rings retains its existing color treatment. Age coloring retains its original continuous scale; hierarchy tint does not change the age meaning.

Rectangular chart labels use 14-point names and 13-point sizes. Where a region has sufficient height, names can wrap over at most two lines, and the size follows below without overlapping. Short headers retain a single bounded line. The Contents list also allows two-line names, preserving the existing size, file count, percentage, selection control and path help. Hover captions still provide the full selected target context. No page animation, delayed sizing, new task or selection authority was introduced.

[Blocks, dark](native-map-hierarchy-treemap-dark.png), [Columns, light](native-map-hierarchy-icicle-light.png) show the long-name component fixture. These are component-host captures, not physical-frame measurements.

## Verification

- **56 focused native functions pass** (40 XCTest +16 Swift Testing), with no skips. Coverage includes geometry/weights, linked chart-list feedback, exact path navigation, stale accessibility retirement, summaries, disabled maps, teardown and appearance-only updates.
- Thirty layout/render combinations cover all three map modes, allocated/unique/age/long-name/expanded states and both appearances at 1112×704. Rectangular name/size layers are checked against their region label bounds and against each other. This does not replace the whole-app size/state matrix.
- Contrast checks now include all fixture regions across the three modes and both color modes/appearances: 60 observations, minimum 6.77:1. This is a scoped fixture result, not a blanket accessibility certification.
- Existing synchronous hit/hover/format/navigation measurements are retained in the JSON evidence. Pointer queries rebuild no geometry. They do not prove real frame rates; scheduling outliers, including a 15.1ms maximum in the unchanged Rings hit path, remain visible rather than being discarded. No comparative speedup is claimed.
- An attempt to acquire the older duplicate QA bundle returned `timeoutReached` twice. A subsequent process inventory did not show that bundle running; this is not evidence of a renderer hang. The independent Apps QA369 was responsive and supplied the live baseline. The normal installed app was not replaced.

## Live and package acceptance

Prepared370 passes strict deep signature verification. Live370 verifies Columns → selected app folder → Command-Up → root breadcrumb; Blocks, in-app expansion and Escape restoration also retain the correct targets and normal workspace. The same scan remains 17 files /221 KB. These settled observations do not prove physical frame timing.

Expanded Blocks revealed a narrow `Preferences` tile split into two short fragments. The candidate is preserved for comparison. Source `943a005` enables wrapping only when the name region is at least 140 points wide (and 70 high); narrow labels retain one line and exact full names in help/accessibility. The complete focused 56-function suite passes again. Prepared **0.8.125 /371** passes strict deep signature verification. Live371 reopens the same saved 17-file/221 KB scene. Expanded Blocks now keeps the narrow name on one line, with its size below and its exact full name in accessibility. Expanded Columns renders after changing mode; Escape restores the normal chart and its three Contents entries. The ten original owned fixture files remain byte-identical. No cleanup selection or removal was performed. [Machine-readable evidence](native-map-hierarchy.json).

No Go, API or web implementation changed in this pass, so their previous checks were not repeated. Whole-app layout, frame-time, broader design and the other parent workstreams remain open.

## Preservation and cleanup

All **97 prior comparison apps /485 tracked bundle files**, the final371 bundle, previous preview/App fixtures, and pinned web manifests retain their hashes. The independent QA app contains371; the normal target is unchanged. Candidate370 remains available for comparison with its narrow-wrap issue explicitly recorded.

Unused owned Swift build, Go cache and temporary renders were removed only after terminal process checks and fresh no-open-file, UID/device/inode/non-symlink checks. **1,377,599,488 allocated bytes /12,889 files** were removed. Retained package and fixture hashes were reverified afterward; source and the two inspected evidence images remain.
