# Opening the Browse file list

Build 0.8.671 (917) reports the first directory or large-file read in the fixed footer beneath the table. Existing rows, pending parent-folder navigation, error recovery, empty results and restored scroll positions keep their respective presentations. In 916, a foreground recording of the 2,000-entry directory shows the central spinner at 120.1 ms and still at 155.0 ms. The populated result is visible by 193.0 ms. [Compare actual window frames](../../dist/native/Comparisons/916-917/browse.html).

## Chart work on entry

In 916, configuring a folder on entry to Browse walked the map twice and built both sunburst layouts even in List. The linked highlight, readout and list receivers consume a node and its path. In 917 the first receiver builds a single lookup of those nodes, before hover or keyboard input. The lookup respects the four displayed levels, separate allocated/unique ancestry, summary buckets and visible zero-size top-level rows. Folder base paths and hover ancestry match the original filesystem spelling.

Five alternating release-optimized trials used the same 2,220 descendants. Each timing includes configuring the root, looking up its identity and retiring the context. The chart trial also registers a receiver and verifies the first highlight. Each reported trial was the median of 75 iterations after five warm-ups. For the list path the medians across trials were 1.595 ms in 916 and 0.001 ms in 917. For the chart they were 1.604 ms and 0.789 ms. These intervals measure map interaction preparation separately from constructing the table or drawing the screen. [Per-trial timings](../../dist/native/Comparisons/916-917/hover-index.json).

## Native behavior and data reads

The final focused run passed 80 XCTest cases and 32 Swift Testing cases. A deliberately held response verified that both List and Large Files report loading below the table, clear the message after rows arrive, and retain the scroll view's bounds. Other checks cover entering folders, parent return, pointer and keyboard highlighting, protected rows, empty results and stale hover registrations.

An isolated build 916 helper served a saved fixture after loading its root map. The first loopback directory request took 8.12 ms for 2,000 entries (394,146 bytes), and the median of the next 15 was 6.43 ms. A separate optimized Swift process decoded the same bytes using the actual EbbCore response model. Its first decode took 7.33 ms and subsequent median was 5.69 ms. These isolated component timings do not apportion the app's click-to-frame interval. [Directory read and decode observations](../../dist/native/Comparisons/916-917/directory-read.json).

## Foreground pointer measurement

The signed packages each completed four measured fresh launches after warm-up on a Mac14,9 running macOS 26.7.1. Build order alternated. Each launch opened the 2,000-entry list twice, scrolled it on both visits and returned to Storage. All 32 destinations were reached with unchanged window bounds. Each return restored the earlier scroll position. The source fingerprints matched and the helpers exited.

| Median over four launches | 916 | 917 |
| --- | ---: | ---: |
| First Browse click to first observed content change (ms) | 136.2 | 131.9 |
| First Browse click to last observed content change (ms) | 192.5 | 191.4 |
| Return to Browse to last observed content change (ms) | 108.9 | 107.0 |
| Desktop CPU over two round trips (ms) | 677.1 | 682.8 |
| Desktop physical footprint during navigation (MiB) | 59.3 | 59.9 |

The paired package measurements do not establish an end-to-end speedup or lower CPU or memory use. They separate the improvement inside hover preparation from the larger first-entry interval. [Navigation, scroll and resource observations](../../dist/native/Comparisons/916-917/navigation.json).

A separate window capture of the final 917 package shows the footer status at 134.8 ms and the populated table at 194.4 ms. Its window sampling recorded exactly those two distinct workspace changes. Another foreground run switched from Rings to Blocks and Columns, checked the actual hover caption in each, opened the highlighted folder, returned to its parent, and went back to Storage. All ten expected destinations and interaction states were observed. [Chart interactions](../../dist/native/Comparisons/916-917/chart.json).
