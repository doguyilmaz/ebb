# Scrolling as a saved list reopens

Build **0.8.652 (898)** lets a new vertical scroll gesture take control of the shared native list while it is restoring an earlier position. When a flipped table is already at the requested top position, the scroll view also skips an explicit second document layout. Row reveals and nonzero offsets still wait for the post-reload row geometry.

## Window reproduction

In a 440 × 320 AppKit window with 500 rows, start at 400 pt, queue a return to 2,000 pt, then deliver a downward mouse-wheel event before layout. The previous implementation ended at 2,000 pt. The updated test waits for AppKit to apply the wheel event and checks that the viewport advances from 400 pt and that its reported position matches the visible one. A separate test delivers residual momentum after a request to show row 350 and verifies that the row appears. The events are synthesized in the window test.

An instrumented native table received one extra synchronous document layout for a return to an already visible top in the earlier implementation and zero in the updated one. The tests cover the Browse table’s asymmetric horizontal insets, jumping to a specific row from the top, and returning to the top from further down. All 101 focused XCTest cases passed, including file tables, app lists and grids, Browse first entry, and operation history transitions.

## Signed Storage → Browse List → Storage

The pointer driver alternated builds on the same Mac after one warm-up per build. Four fresh processes per build each completed three circuits through the 2,000-entry generated root. All 24 Browse entries verified the populated list footer. All 48 measured page changes reached the destination with stable window bounds and an uncovered window. Saved data and source fingerprints matched, and the owned helper exited after each launch.

| Median | 897 | 898 |
| --- | ---: | ---: |
| Click to first observed Browse content change | 112.02 ms | 111.62 ms |
| Click to last observed Browse content change | 112.02 ms | 113.39 ms |
| Desktop CPU over three circuits | 839.1 ms | 852.2 ms |
| Desktop physical footprint during the circuits | 51.57 MiB | 52.53 MiB |
| Helper CPU over three circuits | 13.9 ms | 13.6 ms |
| Helper physical footprint during the circuits | 10.74 MiB | 10.95 MiB |

The first-change ranges overlapped at 93.83–145.35 ms and 89.63–172.31 ms. The paired run shows no overall navigation speedup. It measures foreground window changes after a synthetic mouse click. Physical scrolling, display frame deadlines and long-session memory behavior remain open. [Raw samples](../../dist/native/Comparisons/897-898/pointer.json).

Reproduce the pointer run with `scripts/native-launch-benchmark.py <897.app> --against <898.app> --scenario small --runs 4 --navigation-cycles 3 --navigation-route browse-list`.
