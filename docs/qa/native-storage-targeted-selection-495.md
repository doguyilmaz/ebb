# Verify the chosen storage location

November 25, 2026. Prepared app **0.8.249 /495**.

Selecting a listed cloud folder now sends its path and displayed object identity directly to `/storage/selection`. The service compares that identity on the same descriptor that provides the root and volume identity for the bound scan. The picker accepts a response only for the current selection, connection and expected identity. The capture uses the existing metadata-only, no-materialization path. Scan admission still uses the dedicated bound route.

A failed list refresh keeps the previous rows, selection and scroll position. The footer labels the retained list and prompts for a refresh. Details shows the refresh error. A successful refresh checks the selected row against the new observations before running a fresh capture.

## Verification

- The request fixture recorded one initial catalog read and one capture per selection attempt, including a replaced-folder response. The failed-refresh fixture kept all rows and the selected row, invalidated the earlier capture and required a successful refresh and new capture before scanning.
- The native 80-row mount stayed at its last row across the refresh error. The scroll view and footer position were preserved. The light and dark renders included a long selected folder, the retained-list notice and the disabled scan action.
- In the live native UI, the isolated `Studio Drive` folder was replaced after the picker read its catalog. The selection was refused and disabled scan admission. The previous scan kept its root and ID. After refresh, selecting and scanning `Studio Archive` saved exactly that root with a bound identity. All three original fixture hashes matched after the run.
- The affected Go race tests and the signed helper's native integration smoke passed. The previous package's metadata, desktop executable and helper hashes matched.
- Focused Swift validation passed 16 XCTest and 11 Swift Testing cases.

The live UI used local folders in an isolated CloudStorage namespace. Actual provider hydration, offline and disconnect behavior remain open.
