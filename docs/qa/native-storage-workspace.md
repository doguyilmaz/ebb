# Connected Storage and Browse workspace

Comparison candidate `0.8.59 /305`, source `dc9c6b3`, after `0.8.58 /304`. This pass addresses the user's request for a stronger composition, not just matching card heights. No feature or chart destination is removed.

| Before | Revised composition / verification target | Why |
| --- | --- | --- |
| A large capacity ring competes with a small scan map | Compact capacity context above a substantially larger interactive file map | The main visual should help locate space, with the whole-disk total clearly distinguished from the current scan |
| Storage, review and age distribution are detached cards of similar weight | One shared workspace, with a main map and an aligned review/age region | Give the page one primary task and a coherent reading order |
| Expansion and folder navigation are small disconnected icons | Retained expand controls plus a labeled Browse action | Keep detailed tools discoverable without a tutorial |
| Browse's folder location reads as a small breadcrumb alone | Readable current-folder title, breadcrumbs and an always-present parent action | Make location and the route back understandable in every chart mode |
| The chart and its list look like unrelated surfaces | A shared surface with a quiet, separated contents area | Make hover/color/selection relationships easier to interpret |
| Item names compete with byte values on the same short line | Names have their own line; sizes/counts/percentages form a secondary row | Improve scanning without shrinking text or removing selection controls |

## Retained capabilities

Capacity details and its full ring remain available through Disk details. The main disk map still supports folder navigation, selection, inspection, summary-to-directory handoff and pane expansion. Age distribution and its expansion remain visible. Cleanup still opens the review list and does not remove anything directly. Optional categories/history remain under More about this scan. Browse retains Rings, Blocks, Columns, List and Large files, parent/breadcrumb navigation, age/unique display choices, filtering, linked hover, selection and folder details. Native map geometry/caching/admission and deletion authority are unchanged.

## Verification required

Inspect actual native light/dark renders and live full-window composition. Default Storage must fit the supported initial viewport without an outer scroller; expanded optional details may scroll. The main map must be visibly larger, with aligned workspace headings and readable age rows. Check all Browse modes and parent navigation, retain chart/list positions while a folder read is pending, and verify selection/summary behavior. Passing layout tests alone does not establish visual quality or measured smoothness. Record failures and corrections before delivering a comparison build.

## Native verification so far

The complete native suite passed 737 tests (503 XCTest plus 234 Swift Testing); two optional fixture-dependent integrations were skipped. The full run includes light/dark, small/large and dense landing layouts, linked chart/list hover, selection, summary handling and loading-frame checks. After the final explicit low-space caption, all three landing-layout checks passed again on the final source.

The first focused layout run exposed a 2.56-point heading misalignment caused by the review region compressing its content. Increasing the review region to 184 points and reallocating the age region corrected the actual layout; the two-point alignment assertion was not relaxed. The refined focused run passed eight tests.

Across 2,000 native hit queries per chart, median/p95 times in the full test run were Sunburst 68.083/136.291 µs, Blocks 42.375/122.958 µs and Columns 19.875/36.25 µs, with zero geometry rebuilds. Linked native hover transitions also avoided stationary page publications and geometry rebuilds. These are instrumented fixture timings, not physical pointer latency, frame-rate measurements or a before/after speedup claim.

The final-caption check initially stopped before executing tests: the incremental SwiftPM plan omitted the executable entry-point rename flag, causing duplicate `_main` symbols from the desktop and test runner. Replanning with `--disable-build-manifest-caching` restored `-entry-point-function-name EbbDesktop_main` in the generated build description. No application entry point or test was removed to bypass the failure. The replanned run passed all three selected tests. SwiftPM documents this rename in its [build description implementation](https://github.com/swiftlang/swift-package-manager/blob/main/Sources/Build/BuildDescription/SwiftModuleBuildDescription.swift).

## Retained native renders

- [Dense Storage, minimum size, light](images/redesign311-storage-small-light.png)
- [Dense Storage, larger size, dark](images/redesign311-storage-large-dark.png)
- [Browse Blocks with long names and summaries](images/redesign311-browse-blocks-long-light.png)
- [Browse Columns, unique allocation, dark](images/redesign311-browse-columns-dark.png)

These are real AppKit/SwiftUI renders with deterministic fixtures, not mockups or proof of live frame rate. All generated fixture renders were inspected selectively, not each of the 603 output images.

## Build-environment failures and recovery

The normal release build succeeded, but the helper link failed in `dsymutil` with `No space left on device`. No candidate was published by that failed attempt. To retain the exact compiled Swift product while freeing space, its SHA-256 was recorded, the executable was copied within the identity-checked owned build root, and completed release objects/module caches plus temporary renders were removed. Four native renders had already been retained above. A temporary packaging-only copy of `native-app.sh` reuses that exact release executable; helper compilation, bundle metadata, signing, destination fingerprint and atomic publication checks are unchanged. Source and existing comparison apps were not altered as a workaround. Final packaging results are recorded below.

## Live native QA and delivery

The isolated `0.8.59 /305` app opened the existing SampleDisk fixture with the initial Storage pane entirely visible and no outer scroller. Capacity, the main map and age distribution expanded inside the workspace and restored with Escape. Opening More about this scan introduced the expected optional scroll area with categories and history; collapsing it restored the initial fit.

Opening Library from the overview map entered Browse at the correct path. In Blocks, the Caches contents row opened Library/Caches and Parent returned to Library. In Rings, its native center action returned to SampleDisk. In Columns, a screenshot-grounded click directly inside the Library segment opened Library and Parent returned to the root. Browse expansion preserved its mode controls and Escape restored the shared chart/list surface. The original Columns preference was restored; visited rows remained unselected. Returning to Storage preserved its initial fit. No real scan, cleanup, Homebrew, service change or Settings save was performed.

The private QA app was quit and its absence verified; Preview remained running. Prepared comparisons302–304, the new305 source bundle and normal277 target passed strict deep signature and fingerprint checks. The normal target was not replaced or restarted. The fixture installer hash remained unchanged. The packaged helper was built and signed, but live GUI QA attached to the existing isolated runtime: this is not a claim of complete packaged-helper integration.

Prepared comparison: `dist/native-refined/Prepared/0.8.59-305/ebb Refined.app`. [Machine-readable evidence](native-storage-workspace.json) includes exact hashes, test results, timing limits, live actions and build recovery. Both owned temporary roots were removed after work completed. Across debug, completed release/render and final cleanup, 1,146,728,448 allocated bytes of temporary artifacts were removed; this is cumulative artifact cleanup, not a guarantee of current disk free space. Four reference renders and all comparison apps remain.

## Still open

This is a stronger composition checkpoint, not acceptance of the final product-wide brand or completion of the goal. Physical hover/trackpad motion and FPS remain unmeasured. A delayed first Storage-to-Browse handoff still needs a controlled transport reproduction before diagnosing a flash or changing snapshot authority. The Duplicates comparison/scope redesign, Cleanup journey, reference feature/ownership inventory, cloud safeguards, broader maintenance gaps and distribution readiness remain in the main workstream. No safety or reference-parity guarantee is inferred from this UI pass.
