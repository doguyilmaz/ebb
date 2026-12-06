# Navigation between Apps tabs

Build **0.8.634 (880)** switches the contents of the Apps pane together. A tab change publishes the new tab once. It previously also published the existing workspace section and an empty Homebrew review. The parent tab view and Homebrew sheet host now observe the models that supply their content. The Library table keeps its place while hidden and becomes interactive when the tab is visible again.

## Foreground measurements

The two signed packages used the same sandboxed saved scan and 128 generated apps on an Apple M2 Pro. Each had one warm-up and two measured launches in alternating order. Each launch made two circuits through Apps, Storage and the three Apps tabs. The table shows medians in milliseconds. For each action, the probe measured from the accessibility press to the first and last material change in captured window pixels. Fresh app checks can continue after the first change.

| Destination | First change, 879 | First change, 880 | Last change, 879 | Last change, 880 |
| --- | ---: | ---: | ---: | ---: |
| Library | 168.1 | 163.6 | 777.0 | 765.9 |
| Updates | 139.5 | 133.1 | 258.2 | 133.1 |
| Left behind | 72.4 | 56.5 | 185.0 | 56.5 |
| Return to Updates | 83.9 | 79.1 | 83.9 | 79.1 |
| Return to Left behind | 51.2 | 59.9 | 51.2 | 59.9 |
| Storage | 94.3 | 93.2 | 94.8 | 93.2 |
| Apps | 116.0 | 100.3 | 581.3 | 570.8 |

Updates and Left behind reached their final visible state earlier. First content on a Library return was still about 164 ms. Reopening Apps directly on Left behind took longer in this sample. All 72 measured actions reached their required labels in an unobscured foreground window of unchanged size. The source and saved-data fingerprints matched, and each auxiliary process exited when its app quit.

Desktop CPU time over two circuits was 4.35 s on 879 and 4.15 s on 880. Median lifetime peak footprint was 65.27 and 65.41 MiB, respectively. Helper CPU was 0.74 s on both builds. [Captured windows and per-process observations](../../dist/native/Comparisons/879-880/apps-pages.json.gz)

## Native list and grid

The return test mounts a 2,048-app inventory, scrolls to a distant app, unmounts the pane and adds two entries. The restored 2,050-app library keeps the same top app and offset. Its table contains seven materialized application cells and its icon grid contains six tiles at the tested size. A jump to the explicitly chosen app still takes priority over the saved position. The hidden table rejects a selection change and restores the highlighted app on return. [Regression tests](../../macos/Tests/EbbDesktopTests/AppLibraryReturnTests.swift)

A separate 880 debug probe mounted the Apps pane on Left behind with 128 saved entries, switched to Library, visited Left behind, then returned to Library with its table retained. Across 23 measured windows the median synchronous layout was 51.4 ms on first construction and 11.4 ms on return. This measures AppKit/SwiftUI layout, excluding the helper, screen capture and accessibility input. First construction remains a distinct cost to investigate.

The focused run passed 91 XCTest cases and 40 Swift Testing cases. The expanded return and virtualization tests also passed.
