# Apps library: native icon browsing

Delivered checkpoint `0.8.56 /302`, source `fe88127`, on `feat/native-redesign`. This adds an alternative library layout without removing the list or changing removal authority. The broad redesign goal remains active.

| Before | After / verification target | Why |
| --- | --- | --- |
| Apps has one name-first list layout | A persistent List/Icons choice beside search, with a native two-column icon collection | Let people recognize apps visually while preserving the detailed list |
| A layout switch could become another inspection trigger | Reuse the same path selection and immutable listing; no new scan solely for the view mode | Keep presentation choice separate from filesystem work |
| A custom grid could instantiate every app icon | AppKit collection item reuse and the existing exact-revision presentation cache | Bound live views/reads to the viewport and keep warm transitions immediate |
| Hover could publish whole-page state | Native per-tile pointer/selection feedback | Respond without rebuilding the workspace |

The collection uses AppKit's [registered reusable items](https://developer.apple.com/documentation/appkit/nscollectionview/register(_:foritemwithidentifier:)-6s4i) and path-based selection mapping. SDK declarations were checked for scrolling semantics: `nearestHorizontalEdge` is the nearest top/bottom edge, despite its easily misread name. Native fixtures cover filtered/retired selection, passive refresh anchors, reuse cancellation and teardown; live pointer, arrow-key and accessibility selection were also exercised.

List remains the default while this alternative is evaluated visually. The pane width and inspector geometry are retained. Name/location, running state and selected-app inspection captions remain available in both layouts. The broader Apps visual direction and reference parity are still active work.

## Issues caught during verification

The first native fixture exposed a real one-column fallback: AppKit requested item sizes before narrowing the document for the scrollbar clearance inset. Reading the document/clip bounds alone still produced two 151-point cells for a 320-point layout. The corrected measurement accounts for the scroll view's content insets before sizing: two 146-point cells, 8-point gap and 10-point section edges. Both isolated collection and full minimum-workspace renders now check the two-column geometry; the tests were not relaxed.

Path selection, filtering out the chosen app, passive insertion above a scrolled viewport, initial offscreen selection, disabled/reused/retired actions, preference persistence and release of the binding owner/snapshot have passing native fixture coverage. A 1,000-app fixture created six attached tiles; 200 caption/running updates reused the same visible item and kept the viewport. This is a controlled component measurement, not a whole-app FPS or leak-free claim.

Full-view layout switching also checks that the current inspection ID, edited file selection and exact outline instance survive List/Icons transitions, with no HTTP writes.

## Verification and delivery

- Full native suite: **723 passed**, two optional environment-dependent tests skipped (489 XCTest passes, 234 Swift Testing passes). This run preceded the final two-line word-wrapping adjustment; the final focused run passed **10 tests** including both native layouts and transitions. Logs: `/tmp/ebb-redesign-309-full.log` and `/tmp/ebb-redesign-309-final-grid.log`.
- Live isolated QA: pointer selects Lumen, Right selects Notely, filtering to Renamed keeps the hidden selection until an explicit tile choice. List/Icons transitions retain Renamed Editor, the 4-file / 16 KB removal selection and the right-hand scroll value **1 → 1**. Check again also retains that position/selection; `.vscode-shared` remains kept. Returning from Storage retains the Icons preference; the existing section-entry flow does recheck the selected app. That navigation check is not evidence of preserved inspection/scroll across pages.
- Prepared comparison bundle: `dist/native-refined/Prepared/0.8.56-302/ebb Refined.app`. Candidate, isolated QA and normal target pass strict/deep signature validation. The normal target and previous `0.8.55 /301` fingerprints are unchanged. The QA app was updated while closed, tested, restored to its prior List/search preferences and quit. No real cleanup, reset, uninstall or Homebrew mutation was performed.
- Three inspected component captures remain in `images/redesign309-*`; full suite renders are not all manually reviewed. The fixture app bundles often show generic icons, so this is not a production icon-art comparison. Physical hover and whole-app frame-time/leak profiling remain unverified.
- Finished owned build/render artifacts totaling **1,101,615,104 allocated bytes** were removed after all jobs drained. Prepared `.app` candidates remain available.

Detailed hashes, tests, live observations and cleanup evidence are in [native-app-library-icons.json](native-app-library-icons.json).

Open observation for the next interaction audit: invoking the search Cancel accessibility action while the QA window was in the background changed the control text without publishing the filter. Foreground pointer clearing worked. Reproduce foreground AX behavior and inspect target/action propagation before deciding whether this is an accessibility defect or an automation limitation; it is not yet a confirmed product defect.
