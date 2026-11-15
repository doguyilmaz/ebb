# Apps library: native icon browsing

Work in progress on `feat/native-redesign`; this adds an alternative library layout without removing the list or changing removal authority.

| Before | After / verification target | Why |
| --- | --- | --- |
| Apps has one name-first list layout | A persistent List/Icons choice beside search, with a native two-column icon collection | Let people recognize apps visually while preserving the detailed list |
| A layout switch could become another inspection trigger | Reuse the same path selection and immutable listing; no new scan solely for the view mode | Keep presentation choice separate from filesystem work |
| A custom grid could instantiate every app icon | AppKit collection item reuse and the existing exact-revision presentation cache | Bound live views/reads to the viewport and keep warm transitions immediate |
| Hover could publish whole-page state | Native per-tile pointer/selection feedback | Respond without rebuilding the workspace |

The collection uses AppKit's [registered reusable items](https://developer.apple.com/documentation/appkit/nscollectionview/register(_:foritemwithidentifier:)-6s4i) and path-based selection mapping. SDK declarations were checked for scrolling semantics: `nearestHorizontalEdge` is the nearest top/bottom edge, despite its easily misread name. Keyboard and accessibility selection, filtered/retired items, passive refresh anchors, reuse cancellation and teardown need native fixtures and live verification before delivery.

List remains the default while this alternative is evaluated visually. The pane width and inspector geometry are retained. Name/location, running state and selected-app inspection captions remain available in both layouts. The broader Apps visual direction and reference parity are still active work.

## Issues caught during verification

The first native fixture exposed a real one-column fallback: AppKit requested item sizes before narrowing the document for the scrollbar clearance inset. Reading the document/clip bounds alone still produced two 151-point cells for a 320-point layout. The corrected measurement accounts for the scroll view's content insets before sizing: two 146-point cells, 8-point gap and 10-point section edges. Both isolated collection and full minimum-workspace renders now check the two-column geometry; the tests were not relaxed.

Path selection, filtering out the chosen app, passive insertion above a scrolled viewport, initial offscreen selection, disabled/reused/retired actions, preference persistence and release of the binding owner/snapshot have passing native fixture coverage. A 1,000-app fixture created six attached tiles; 200 caption/running updates reused the same visible item and kept the viewport. This is a controlled component measurement, not a whole-app FPS or leak-free claim.

Full-view layout switching also checks that the current inspection ID, edited file selection and exact outline instance survive List/Icons transitions, with no HTTP writes. Live keyboard/pointer validation and packaged-candidate evidence are still pending.
