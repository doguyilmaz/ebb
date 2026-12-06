# Open the right task from Quick Actions

Build **0.8.513 /759** presented a segmented picker above three actions per group. Similar-image and PDF comparison, earlier installations and some update views required opening Search. The scan-based leftovers route was labelled **Review app leftovers**, which was easily confused with the earlier-installation view.

Build **0.8.514 /760** uses a fixed two-column native panel. The left side switches purpose groups. The right side keeps the original three tasks and gives each group two direct shortcuts. The Apps group names the scan-based cleanup route separately from **Files left behind by apps**. Scan, refresh, service and help stay below the tasks. A long unavailable location displays its status while the footer controls retain their positions.

The same destinations lead the blank task search opened from each group. The palette identifies that group in the scope row and searches the full catalogue as soon as the user types. The regular search field retains its own query and selection.

The old native list could keep a selected result offscreen when new ordering moved it to a different row. The new list retains its identity, reveals the new row and opens that same result on Return. Keyboard navigation reads the already ranked results and locates the current selection with one search through that list.

## Native verification

The isolated reorder test failed on the previous source. The final run passed 56 focused XCTest cases on the catalogue, native results, panel layout, first-scan and saved source, and the exact destinations after popover dismissal. It includes a real AppKit popover on two trailing-edge positions within the active display, six captures across task groups and appearances, and the mounted long-path transition.

The locally signed 760 app passed strict, deep verification and its bundled helper passed seven bound scan, duplicates and review checks. A re-signed copy with an isolated Demo home opened Similar PDFs directly from the popover. From Manage apps, Find a task opened Spotlight with that group visible. Typing `compare photos` and pressing Return opened Similar images. A separate event replay focused the first group with Tab, moved focus and selection to Manage apps with Down, and dismissed with Escape. The temporary app and helper exited.

## Keyboard selection workload

The measured code was extracted from the prior and current `PaletteSearchState` methods and built with Swift optimization. Each sample performs 1,200 selection advances and retreats across the lower half of the displayed list. Seven pairs followed warmups in alternating order.

| Commands | 759 median | 760 median |
| --- | ---: | ---: |
| 56 | 550.8 ms | 14.2 ms |
| 180 | 5,696.8 ms | 42.9 ms |

The benchmark covers the selection computation with the same `@Published` selection state. Native event delivery, table drawing and compositor frame timing remain separate checks. The foreground work used synthetic input on one display. VoiceOver, Reduce Motion and multi-display use remain open.

[Before and after, all groups and both appearances](../../dist/native/Comparisons/759-760/quick-actions.html) · [Keyboard workload samples](../../dist/native/Comparisons/759-760/selection-workload.json) · [Workload source](../../dist/native/Comparisons/759-760/selection-workload.swift) · [Native placement](../../dist/native/Comparisons/759-760/popover-placement.json) · [Verification record](../../dist/native/Comparisons/759-760/verification.json)
