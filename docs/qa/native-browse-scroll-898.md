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

## Workspace animation control

A temporary release build disabled only the enclosing section-change animation on entering Browse. The packaged helper and scan fixture were identical. Each variant completed four measured launches of three trips after a warm-up. Ordering alternated. Both variants report build 898 in the raw data, with the prepared app first and the diagnostic second.

The median first visit reached its first visible change in 120.9 ms with the production animation and 114.2 ms with the control. The last changes on first visit appeared at 193.9 and 191.4 ms. On the eight return visits per variant the first and last change medians were 104.8 ms in both. Sampling 5,115 pixels in the workspace also revealed the same two stages on every first visit. First, 906 pixels changed by more than 24 intensity levels in at least one RGB channel. A later frame changed another 146 or 147 pixels by that threshold. The samples locate a second visible update on first entry but do not identify its contents. Browse keeps its existing transition. [Comparison with pixel and delivery timings](../../dist/native/Comparisons/897-898/animation-control.json).

## Wheel input and return in the signed app

The `browse-list-scroll` route sends a 460-pixel wheel input over the native table, waits for the vertical scrollbar to move and settle, then uses the sidebar to visit Storage and return. It compares the native scrollbar value with the previous settled position and avoids enumerating table rows. Ordinary page timings on the `browse-list` route exclude this check.

After warm-up, two fresh launches completed 20 circuits each. Both started with the list at the top. All 40 wheel inputs advanced the list, and all 38 later returns matched the previous scrollbar value exactly. The final position was 7.97% of the scrollable range in both runs. Each run took about 38 seconds and preserved the generated fixture. Desktop CPU was 6.71 and 6.48 seconds over those circuits, and helper CPU was 16.6 and 20.0 milliseconds.

Desktop physical footprint rose from 51.70 and 51.45 MiB after the first circuit to 58.36 and 58.19 MiB after the twentieth. Most of the increase occurred between circuits eleven and twelve, around 30 seconds after launch, when the desktop open descriptor count fell from 21 to 19. Helper footprint stayed between 10.88 and 10.92 MiB at the checkpoints. These measurements do not establish what allocated the additional desktop memory. [Per-circuit positions and process counters](../../dist/native/Comparisons/897-898/scroll-return.json).

Reproduce with `scripts/native-launch-benchmark.py <898.app> --scenario small --runs 2 --navigation-cycles 20 --navigation-route browse-list-scroll --idle-seconds 5`.

A separate control used the same 2,000 entries and 20 circuits, with the list at the top throughout. In the measured process, desktop footprint went from 51.89 MiB at 29.9 s to 57.11 MiB at 31.6 s and finished at 57.16 MiB. Its warm-up process went from 53.64 MiB at the first checkpoint to 53.91 MiB at the last. The observed jump can occur without moving the viewport. [Control samples](../../dist/native/Comparisons/897-898/no-wheel.json).

With no clicks, another control stayed in Storage for 38 idle sampling intervals. It used the same generated 2,021 files and two saved snapshots, launching directly with app timing and without Accessibility polling, window polling or screen capture. The fixture generator supplied the same 1,993 additional root files without requesting a navigation route. Both the warm-up and measured processes rose from about 38.2 MiB at 15 s to 43.5 MiB at 16 s. Only the measured process was inspected with `vmmap -summary -wide`, roughly 14 and 39 seconds after launch. The later map contained a 4,960 KiB resident region classified as `MALLOC_LARGE (empty)`; that region was absent in the earlier map. Meanwhile, the reported allocated bytes across malloc zones went from 19.7 to 19.6 MiB. This accounts for most of the idle footprint increase without a growing set of live heap allocations between these samples. The allocation site during navigation and full-session leak behavior remain unverified. [Idle counters](../../dist/native/Comparisons/897-898/idle.json) and [allocator summaries](../../dist/native/Comparisons/897-898/idle-vmmap-summary.json).
