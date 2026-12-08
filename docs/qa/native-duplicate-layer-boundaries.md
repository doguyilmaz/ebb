# Duplicate native drawing boundaries

November 17, 2026. Follow-up to [the persistent 361 paint failure](native-duplicate-unified-rows.md). All seven parent workstreams remain open.

## Hypothesis and controlled candidates

The 361 failure affected two separate native representables: preview-caption text and copy-row metadata/actions. Accessibility contained the right values while later no-input captures still omitted them. This points to drawing/geometry lifecycle rather than absent model data, without establishing the exact compositor mechanism.

Apple documents that explicit `wantsLayer` creates an AppKit-managed backing layer and prevents that view from being flattened into an ancestor's layer. AppKit continues to own its drawing and subviews; the code must not manage the backing layer directly. [Apple's wantsLayer documentation](https://developer.apple.com/documentation/appkit/nsview/wantslayer) and [resize redraw policy](https://developer.apple.com/documentation/appkit/nsview/layercontentsredrawpolicy-swift.property) informed this bounded experiment.

- **0.8.116 /362:** explicit backing on `DuplicateCaptionView` and the copies scroll view. Broad → reference painted completely. Reference → broad still omitted both copy rows' trailing metadata/actions, including in a second capture without input. This candidate is preserved for comparison but is **not an accepted fix**. Its patch is retained at `/tmp/ebb-duplicate-362-candidate.patch`.
- The follow-up removes the scroll-view change and places the explicit boundary on `DuplicateCopyRowCell` instead, retaining the caption boundary. No custom layer, redraw call, timer, async layout hop, identity reset, new animation or matching/removal behavior is introduced. The intended boundary belongs to each virtualized cell that lays out the filename, metadata and actions.

**0.8.117 /363 also failed**: broad → reference was complete, but the reverse transition again omitted the right-side copy controls. Neither layer-boundary candidate was retained in source.

## Geometry diagnostic 364

The diagnostic package **0.8.118 /364** returns to 361 behavior and emits only native frame/bounds/visible-rectangle/type information behind an explicit QA environment flag. It logs no file paths, contents, identifiers or tokens. The source is archived at `/tmp/ebb-duplicate-364-trace-source.json`; the scoped unified-log stream is `/tmp/ebb-duplicate-364-geometry.log` and was stopped after capture.

During the incomplete narrow result, each copy cell measured 697×60. Its metadata region was (391,0,140,60), Keep (539,0,112,60), Finder (659,0,38,60). The cell and children were not hidden and all regions remained inside the row. Metadata text fields measured 132×20 and 132×18, also within the region. This disproves zero-width/offscreen/hidden fields as an explanation for that captured state; it does not prove the exact backing-store failure.

The wide result initially omitted right-side content but a later no-input capture was complete. Narrowing then omitted row controls in both the immediate and next no-input captures. A much later no-input observation was also complete. Therefore the recorded problem can recover without clicking; neither screenshot timing nor these geometry logs establishes a precise delay or physical frame rate. The failure remains unacceptable, but its duration and capture-system contribution are still unmeasured.

## Auto Layout candidate

The next candidate replaces manual child-frame assignment in the composite copy cell with native constraints, including its existing 60-point minimum height. The initial constraint version exposed a zero-height fitting result for the metadata region; the existing containment assertion failed 16 times. Declaring the row's minimum height corrected the fitting contract without weakening the checks. Diagnostic source and its environment flag were removed from this build.

**0.8.119 /365 was also rejected.** Its 93 focused functions passed (one helper-dependent integration function skipped), but live broad → reference still omitted right-side controls and text in the first capture. The production cell was restored to source `8162244`. The more informative containment-assertion failure message is retained; no assertion or tolerance changed. The constraint experiment is archived at `/tmp/ebb-duplicate-365-candidate.patch`.

## Independent capture control and conclusion

A control using macOS's native screenshot keyboard workflow created no file in the configured screenshot directory. Acquiring `/System/Applications/Utilities/Screenshot.app` through CUA then returned `timeoutReached`; Escape left the QA app in its ordinary comparison view. No independent OS screenshot was obtained. The native geometry evidence narrows possible causes, but it does not exclude capture/compositor effects.

All three attempted fixes (scroll/caption backing, cell/caption backing, native constraints) are rejected as solutions. No speculative production workaround remains. Diagnostic 364 and comparison 362/363/365 are preserved as experiments; **361 remains the accepted source/package baseline**. The next investigation needs a distinct compositor/frame-time or independent-capture control, not another version of these layout/backing tweaks. Whole-app smoothness and all seven delivery streams remain open.

## Automated checks

Both candidate runs (`/tmp/ebb-duplicate-362-tests.log`, `/tmp/ebb-duplicate-363-tests.log`) executed 91 XCTest functions: 90 passed, one owned-helper integration function was explicitly skipped. Three Swift Testing functions also passed in each run. Existing coverage includes 2,000-copy virtualization, native view/action identity, stale-action rejection, text/date semantics, preview/cache lifetimes, minimum/tall windows, both appearances and content-changing broad/reference transitions. No assertion was weakened.

These offscreen tests passed before the candidate too; they establish regression coverage, not live first-paint resolution. Live acceptance is recorded separately above.

## Restored baseline and cleanup

After reverting all production experiments, the accepted source passed the focused suite again: 90 XCTest functions and three Swift Testing functions passed; one helper-dependent integration function was explicitly skipped. The existing QA app was restored to **0.8.115 /361**, strict-signature checked, and reopened successfully with its fixture environment preserved and geometry tracing disabled.

All **92 comparison bundles /460 recorded files** and all six preview fixtures passed hash verification before and after cleanup. Completed, unused owned Swift scratch and Go-cache directories were removed after owner, identity and open-file checks: **1,371,578,368 allocated bytes /12,838 files**. Experiment packages, logs and patches remain preserved. [Machine-readable record](native-duplicate-layer-boundaries.json). The drawing defect and all seven parent workstreams remain open.
