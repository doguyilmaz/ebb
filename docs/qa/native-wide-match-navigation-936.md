# Opening a wide duplicate match · 0.8.690 (936)

The native outline now answers AppKit’s requests for individual copies. Opening a group or the flat All copies list keeps the original copy offsets. A filtered list stores the included offsets. Repeated requests for the same copy receive the same native item while that outline is current. Retiring an outline invalidates its items, including actions from the previous filter. One recent match with 65 to 16,384 copies can reuse its path index and folder labels after visiting a small match. A different wide match displaces it and a result reset clears it. Larger matches keep only their active index.

The header gives a shorter estimate when the full savings label cannot fit. The amount stays visible, and its tooltip and accessibility label keep the full description. Light and dark fixtures include a 137 GB estimate and an explicitly retained copy.

## Paired native measurements

The two optimized native panes use the same fixture in an AppKit window. One edited match contains 8,192 copies and the driver alternates with a two-copy match. Each of five separate processes per build runs two warm-up selections and 24 measured selections. The executables alternate in both orders on the same Mac. Each timing includes the real list selection and synchronous layout. Every transition verifies the selected match, displayed row count, retained decision and rail geometry. In the first wide view the fixture scrolls to the last row, checks its path and native identity, and returns to the top. It reads the native item counts outside the measured interval.

| Median of process medians | 935 | 936 |
| --- | ---: | ---: |
| Return to the wide match, elapsed | 55.88 ms | 44.48 ms |
| Return, main-thread CPU | 55.85 ms | 44.46 ms |
| Return to the small match, elapsed | 31.51 ms | 31.38 ms |
| Materialized copy items on first display | 8,192 | 6 |
| Materialized copy items after scrolling to the last row | 8,192 | 12 |
| Peak process resident memory | 86.4 MiB | 83.7 MiB |

[Chart and both window appearances](../../dist/native/Comparisons/935-936/navigation.html) · [Per-selection observations](../../dist/native/Comparisons/935-936/paired.json) · [Mounted fixture](../../dist/native/Comparisons/935-936/probe.swift). The baseline source is commit `b86385f`. This measures prepared exact results and synchronous layout. Physical pointer-to-frame latency, cold file hashing and long-session leaks need separate measurements.

The focused native suites passed 75 tests. The signed helper completed the isolated native folder-search flow, including PNG and PDF inspection, reviewing exact paths, fixture Trash, Undo and source checks. The prepared app loaded its saved workspace and map, retained the fixture fingerprints and exited with its helper. The macOS console session was locked during verification. [Helper integration](../../dist/native/Comparisons/935-936/folder.json) · [Packaged launch](../../dist/native/Comparisons/935-936/launch.json).

A separate four-second sample of repeated large and small selections still found main-thread layout work in the copy finder’s SwiftUI anchor preference with the finder closed, and AppKit copy row construction. These call stacks identify candidates for a controlled experiment. [Sampling summary](../../dist/native/Comparisons/935-936/profile.json).
