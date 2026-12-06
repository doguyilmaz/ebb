# Returning to a large Browse list

Build **0.8.651 (897)** reuses the listed byte total and protected paths with the sorted file rows. Reopening the list previously rebuilt a full path set and walked the inventory twice more on the main actor. The checkbox now resolves its attached AppKit row before changing the checked draft. Highlight restoration retains only paths still in the displayed list. The menu continues to capture the paths and operation the user saw and expires when the result changes.

The footer indexes the visible inventory on the first check. Subsequent selection changes share that index until the source array changes. Clearing the draft or unmounting the footer releases it. This also applies when a search narrows or widens the results.

## Native table

Five alternating pairs of debug test processes mounted a 5,000-file, Finder-name-sorted list in an 850 × 440 AppKit window. Each process mounted it once, returned seven times with the same inventory, then changed a file’s protection and mounted it again. Every pass checked the displayed file names, protection mark and number of realized rows. The timing includes the coordinator update and native layout.

| Median elapsed time | Build 896 | Build 897 |
| --- | ---: | ---: |
| First mount, five observations | 74.73 ms | 71.54 ms |
| Return, 35 observations | 20.06 ms | 14.89 ms |
| Changed inventory, five observations | 58.96 ms | 55.24 ms |

All 101 focused native tests passed, including the checkbox-to-row guard, mixed protected selections, stale context menus, filtering, size shares and returning keyboard focus to the originating row. These tests exercise synthetic file inventories. [Mounted samples](../../dist/native/Comparisons/896-897/mount.json).

## Checked items outside the list

A release-optimized calculation used 5,000 visible files and 128 successive two-file drafts. Each draft contained a different visible file and one checked file in another folder. Every operation verified the exact outside path. Across seven alternating trials the earlier subtraction took 41.17 ms in total and the mounted footer’s index took 0.38 ms, including its construction. The first calculation took 0.34 and 0.33 ms respectively. This isolates the calculation from painting the popover. [Calculation samples](../../dist/native/Comparisons/896-897/visibility.json).

## Full foreground navigation

The signed bundles opened in independently staged sandboxes on this Mac. The generated root contained 1,993 files and seven directories, with 2,021 files in the complete tree. After a warm-up the probe alternated the two builds across four launches each. Each launch completed three Storage → Browse List → Storage circuits. The probe checked the populated footer, selected destination, uncovered foreground window, stable window bounds, fixture fingerprints and helper exit.

| Median | Build 896 | Build 897 |
| --- | ---: | ---: |
| Mouse click to first observed Browse content change, 12 entries per build | 111.85 ms | 115.65 ms |
| Mouse click to last observed Browse content change | 115.63 ms | 121.15 ms |
| Desktop CPU over three pointer circuits | 869.2 ms | 872.6 ms |
| Desktop median physical footprint during pointer circuits | 51.65 MiB | 51.96 MiB |
| Helper CPU over three pointer circuits | 13.4 ms | 12.6 ms |
| Helper median physical footprint during pointer circuits | 10.77 MiB | 10.95 MiB |

Separate accessibility-press runs gave first-change medians of 97.14 and 109.51 ms. The table mount and footer calculation improved in isolation. The complete page transition showed no speedup in this workload. The interval includes event delivery, switching the workspace, window composition and capture. Investigating the remaining delay requires profiling those stages. Long-session memory and physical display deadlines remain open. [Pointer observations](../../dist/native/Comparisons/896-897/pointer.json) and [accessibility observations](../../dist/native/Comparisons/896-897/signed.json).

Reproduce the pointer run with `scripts/native-launch-benchmark.py <before.app> --against <after.app> --scenario small --runs 4 --navigation-cycles 3 --navigation-route browse-list`.

A separate signed mouse replay sampled the process every 5 ms for four seconds. Of 661 main-thread samples, ten included the explicit `documentView.layoutSubtreeIfNeeded()` inside viewport restoration. This locates work to investigate on first entry, including the case where the view is already at the top. The stack includes necessary row layout and does not establish how much of it could be skipped. A first attempt with 1 ms sampling failed the Storage frame observation and was excluded. [Main-thread sample](../../dist/native/Comparisons/896-897/main-thread-sample.txt.gz).
