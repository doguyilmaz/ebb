# Native duplicate copy rows

November 17, 2026. Source `8162244`, prepared **0.8.115 /361**. Workstreams 1, 2 and 5; the seven parent streams remain open.

## Reproduction and change

Live QA360 reproduced a persistent missing-controls state in Compare: search for the owned Landscape.png reference, clear the reference, then search all files. The matching-files sidebar returned and narrowed the copies table. Both rows showed their names and paths, but their metadata, Keep and Finder drawing was absent. A later capture without input still showed the omission. Clicking a filename selected the row and made both rows' trailing content appear. Accessibility already contained the controls, and the window was visibly active. This rules out a purely missing data model for that reproduction; it does not identify every earlier paint omission's cause.

Copy rows now use one virtualized native outline cell with four child regions, instead of four separately tiled columns. The filename, metadata and actions share the same resize lifecycle. Group headers identify a representative filename, with identical-copy count and logical size beneath it. All group/copy rows, comparison filters, native keyboard selection, context actions, explicit keeper choices and review gates remain available. Category symbols distinguish photos, PDFs and other files. No file I/O, deletion authority, forced redraw, timer or view identity reset was added.

The existing minimum-window comparison test exposed another issue: in the taller layout, the third required copy ended at y=190 while the viewport ended at y=187. The preview allocation now reserves another 12 points for the native list and its edge insets. The assertion was preserved; both appearances and both supported test sizes pass.

## Automated verification

`/tmp/ebb-duplicate-361-tests.log`: 91 XCTest functions executed, 90 passed and one integration function explicitly skipped because it requires the owned-helper runner; three Swift Testing functions passed. The skipped integration test is not claimed as executed in this wave.

Coverage retains metadata semantics/full accessible timestamps, missing dates, exact keep-target identity, rejection of stale keep actions, cell reuse, 2,000-copy virtualization, scrolling, broad/reference table identity, content-changing transitions, preview ownership/cancellation and comparison sizing. A new repeated-width test checks 720 → 1060 → 600 → 1060 → 720 native viewports: the same composite row survives; child regions and action buttons stay visible and bounded; showing metadata does not select a keeper; clicking Keep still selects the exact intended copy.

Offscreen layout/OCR tests do not establish physical first-frame painting.

## Live acceptance and limitation

The prepared release and the isolated QA app pass strict signature verification. Updating QA preserved its owned fixture environment, all 87 prior comparison apps /435 recorded files, and all six PNG/PDF fixture hashes. Release Swift compilation took 88.30 seconds. Only the owned SampleDisk was searched; no removal was performed.

Live QA361 verified complete broad-result rows on page entry; PNG/PDF row labels and category icons; reference → broad search with complete trailing controls without an extra row click; readable filename-based group headers; native group collapse; and an explicit Keep change from Copies/Landscape.png to Originals/Landscape.png with the correct accessible path and visible radio state.

**The paint acceptance gate remains open.** Broad → reference search still produced missing right-side drawing, including the preview caption as well as copy-row controls. A second capture without input retained the omission. The composite row is therefore a layout/ownership simplification, not a demonstrated fix for the overall paint defect. The reverse transition was complete in this run, but that is not proof that the earlier reverse-direction defect cannot recur. No whole-frame smoothness, compositor timing or whole-app performance claim follows from these captures.

The next investigation must cover the enclosing SwiftUI/AppKit drawing lifecycle, not assume that native column tiling was the sole cause. Preserve the earlier rejected clipping/host-wrapper experiments and avoid retrying redraw timers or identity resets without evidence.

## Preservation and cleanup

After terminal build/test results and a successful no-open-files check for each owned directory, the Swift scratch and Go cache were removed: **1,370,456,064 allocated bytes across 12,818 files**. Directory ownership and identity were checked before removal. The prepared package, prior comparison apps, QA fixture, logs and manifests remain. The repository has only its original working tree. [Machine-readable package evidence](native-duplicate-unified-rows.json).
