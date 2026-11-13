# Native workspace refinement

Branch: `feat/native-workspace`, baseline `feat/native-polish` at `eb25225`. The existing Preview remains running and is not overwritten. The new package uses a separate `refined` variant and identifier.

## Product direction

A disk utility for people who want to understand their storage and decide what to remove. The web app supplies feature/content scope; it does not dictate native layout. The first screen answers available space, what occupies it, and what can be reviewed. Technical attribution, paths and package details remain available one level deeper.

Principles: stable workspace during operations; explicit action/result feedback; one strong primary action; direct chart exploration; native window/scroll/input behavior; readable system typography; restrained, consistent iconography; no fake scan delays or percentage estimates.

Skills consulted: Swift, Emil Design Engineering, Apple Design and UI/UX Pro Max. The generated UI/UX preset proposed conversational UI and web fonts; those recommendations were rejected as inappropriate for this product. Platform typography, progressive disclosure, feedback and spatial consistency inform the implementation.

## References

- [DaisyDisk](https://daisydiskapp.com): inspected its official screenshot for a continuous disk canvas, hierarchy and direct folder exploration.
- [CleanMyMac](https://macpaw.com/cleanmymac): inspected its official product images for clear task/result states and consumer language. Its illustration-heavy branding is not copied.
- [Pearcleaner](https://github.com/alienator88/Pearcleaner): app-removal workflow/content reference. No third-party source code or branded assets are imported.

## Interaction review

| Before | After | Why |
| --- | --- | --- |
| Full-width scan panel appears and disappears above content | Scan state and Stop live in the native window toolbar; details open on request | Scanning never displaces the workspace |
| Large, permanently reserved legacy scrollbars | Native auto-hiding overlay scrollers; table content keeps a stable trailing inset | Subtle scrolling without width changes or covered actions |
| Scan again silently checks only changed folders | Primary Scan enumerates every folder; Check for changes is explicit and separate | The action matches ordinary expectations |
| Very fast completion gives no explanation | Persistent Full scan / Change check / No changes result with scan time | Speed does not look like a failed click |
| Nine equal navigation destinations | Five common tasks, plus More for insights/history/removed items | The common path has lower visual and decision cost |
| Every figure competes in a dashboard tile | Storage overview and review action lead; extra analysis is disclosed | People can act without reading every metric |
| Technical names and paths dominate app cleanup | Plain task labels; full locations can be revealed | Details remain inspectable without becoming the main interface |
| Selection and pending-plan bars push the content | Actions share a fixed footer | Repeated actions preserve spatial position |

## Verified engine issue

An empty incremental update reported one rechecked directory even though it performed zero directory reads. Tests failed at both walk and app levels before the fix. Initial-job accounting now uses the actual count, so an empty change set reports zero. Full enumeration still starts with one root job.

## Iteration notes

First native visual pass: the macOS toolbar did not display the `.navigation` item, and `.principal` status items. The final status view is hosted by an AppKit `NSTitlebarAccessoryViewController` beside the traffic lights, with a native flexible toolbar space keeping actions at the trailing edge. Both are now visible in native QA. No scan-state view exists in the content stack. The small sunburst center also clipped its combined number/unit label; small maps now separate numeric value and unit, and reserve the folder name for larger maps. The rail now supplies its own subdued keyboard-focus surface, retaining keyboard/VoiceOver navigation without the large automatic focus halo on macOS 14+.

Cleanup now opens with categories; group selection has a native mixed state and only selects eligible, non-ignored, non-manual findings. Individual detections, consequences, full paths and evidence remain available under the category. Ring/block/column view names describe their appearance; stored mode identifiers remain unchanged.

The installed engine reports `0.1.6`. Its saved scan inspected during this pass was a full scan of 4,083,183 files, with 38.53 seconds recorded for enumeration. This is a saved result, not a reproduction of the user's specific instant-click observation. The current source's prior primary action requested incremental work; the revised primary action explicitly requests full enumeration. Both paths are tested separately. A no-new-result acknowledgement on a full-scan request now reports that the scan could not be confirmed instead of silently appearing successful.

Fast completions show a brief non-blocking checkmark acknowledgement in the fixed-size Scan control. This is presentation feedback only: no scan work or subsequent input waits for it. The toolbar keeps the completed scan mode/time after the acknowledgement ends.


## Final native QA — 0.4.0 / 206

- The fixed titlebar shows the selected location, current phase/file count, persistent completion mode/time, and an explicit stopped state. Its spinner does not replace the button's accessibility role. Scan/Stop share one fixed-size control. No progress or selection panel is inserted into page content.
- A full scan was started on a generated fixture with 502,500 additional empty folders. Browse remained usable while the toolbar showed live progress and Stop. Stopping preserved the prior map, totals and path; the titlebar said “Scan stopped · previous results kept”. No alert or result replacement occurred.
- Full and change-check requests were measured three times each against the actual packaged Go helper. Full results reported `incremental=false`; unchanged checks reported `incremental=true` with zero rechecked folders. The service omits `changed` when zero; native presentation now handles that omitted value as “No changes found”. See [raw measurements](qa/native-workspace-scan-timings.json). This is controlled workload evidence, not a reproduction of the user's specific original click or a cold-disk benchmark.
- A fresh isolated first launch showed the scan welcome state without claiming a completed scan. Start scan completed on a small real fixture, showed its short checkmark acknowledgement and persistent full-scan result, then opened the populated overview.
- Cleanup categories expand to individual findings; the group/individual checkboxes and fixed footer agree. Review opened the selected item and its exact path/consequence; cancelling retained selection. No cleanup was executed in visual QA.
- Rings drill-down and breadcrumbs, Blocks, Columns, in-pane expansion and Escape restore were exercised. The smaller ring's number/unit remain readable. Light and dark appearance, native overlay scrolling and the 1200-point-wide window were checked.
- Apps retain native list virtualization; full locations expand on request. More exposes Insights, History and Removed files. Settings now lead with appearance and common preferences, disclose exclusions/service/advanced controls, and keep Save in a fixed footer. Large-file tables omit the redundant all-ones file-count column and show locations relative to the browsed folder; exact paths remain in tooltips, details and removal review.
- The generated 502,500-folder fixture was removed after measurement. Existing fake apps/data and the user's real Preview and daemon were not removed or stopped. QA uses its own app identifier and engine port.

Validation: 62 release Swift tests; 386 Go tests across 33 packages; 140 focused race tests; `go vet ./...`; real-engine native integration smoke. The final singular/plural chart-label change also passed all 30 tree-package tests. Strict signatures and package metadata are checked at packaging. UI inspection verifies states/layout, not a measured display frame rate or macOS 12 execution.

## Comparison package

Build: `EBB_NATIVE_VARIANT=refined scripts/native-app.sh 0.4.0 206`.

New app: `dist/native-refined/ebb Refined.app`, identifier `com.doguyilmaz.ebb.desktop.refined`. Preview 0.3.1 / 197 remains at `dist/native-preview/ebb Preview.app`; Preview 0.3.0 / 194 and Studio 0.2.0 / 193 remain preserved. The refined app still follows existing engine ownership: a running engine is reused, and only an app-owned helper is stopped on quit. The installed daemon is still 0.1.6; bundled 0.4.0 engine changes were verified separately rather than replacing that daemon during design QA.

The final real-data pass opened the Refined package against the existing saved scan without starting a scan or cleanup. The titlebar uses a relative calendar day plus time so yesterday's saved result is not presented as a time-only result today. The overview review panel avoids exposing the detector-group count as a product-level category count.


## Active-window style follow-up — 0.4.1 / 210

The previous visual pass accepted the adjoining cleanup cards and did not inspect More while the window was active. In an active window, pointer-opening More reproduced a large automatic blue focus rectangle around Insights. Passing transport/unit tests did not establish the visual quality of those states.

| Before | After | Why |
| --- | --- | --- |
| macOS List ignored the intended vertical row insets; custom category cards touched | Native scroll view with lazy sections and an actual 14-point layout gap | Space belongs to the laid-out row, rather than an unreliable list inset |
| Rounded icon tiles, selected parent surface and repeated child pills competed | One surface per category, plain category icons, selection stays on its checkboxes | The section and its children read as one hierarchy |
| A one-finding category required opening a second near-identical row | Category opens its finding details directly | Removes redundant nesting |
| A custom More popover automatically focused its first SwiftUI button | Platform-native menu handles pointer and keyboard selection | Removes the popover's automatic focus frame and restores menu behavior |
| Custom row/map controls inherited an oversized focus effect | Text-level focus indication on those custom controls | Keyboard position remains visible without a frame around the entire row |

The original focus defect was reproduced with an active window (colored traffic-light controls). Follow-up screenshots cover light/dark layout and mixed-safety, collapsed, expanded, partial-selection and direct-detail states; several of those windows were inactive. Therefore this pass does not establish every active keyboard-focus state. Only generated fixture files were selected, and no cleanup was executed.

The native menu trigger uses a custom-drawn AppKit NSPopUpButton, preserving the rail's vertical icon/caption layout. SwiftUI's standard Menu label flattened that layout during the first visual pass and was replaced before shipping. Mouse selection of History navigated successfully. The automation tool dismissed the menu when sending a Down key, so full keyboard menu traversal remains a manual verification item; this is not recorded as an application failure.

The follow-up also clears obsolete rail focus when a secondary page is chosen, rather than retaining a focus surface on the old primary destination. Empty note editors in finding details open only on request; existing notes remain visible. Removal methods use plain consequences such as “Delete permanently”, rather than raw action identifiers.

Validation for 0.4.1 / 210: 62 release Swift tests passed after the final menu drawing and note disclosure changes. The signed package was built successfully. No engine code changed in this style follow-up.

## Apps and native task entry — 0.5.0 / 213

Related-file cards became a virtualized native outline, with App data / Caches selection, app reset review and exact path access. The native app list owns its overlay scroller and quiet row treatment. The original icon remains; transparent native brand variants supply a readable rail mark and 18-point menu template. Quick actions expose existing tasks without removing pages. See [coverage and remaining work](NATIVE-COVERAGE.md), [UI/validation record](qa/native-apps-0.5.0.md), and [focused change review](qa/native-apps-review-2026-11-14.md). Memory attribution remains open and is explicitly recorded.

## Picker lifetime follow-up — 0.5.1 / 214

A debuggable QA-only before/after workload isolated persistent tag/binding cycles in the Cleanup safety picker. Replacing its tagged SwiftUI ForEach with a native segmented control and explicit teardown removed those cycles in the same workload. All filters remain, and 75 release tests pass. See [the measured comparison and limits](qa/native-picker-memory.md). Full memory graphs and QA debug settings were removed after collection.
