# Live app file review

In Apps → Library, check an installed application after adding one of its preferences or a specific file inside its bundle to Settings → Protection. Build 887 shows the matched rule in the file list and in the review of what stays. The bundle’s protected status still allows a separate, unprotected cache to be reviewed. A settings change observed during inspection invalidates the pending result. A fresh check uses the new rules.

## Functional checks

A packaged helper ran 19 checks in a disposable home. An exact rule protected a preference and a second rule protected a file inside the signed fixture app. Both locations appeared as kept, with the matching rule and no removal measurement. A cache-only plan named both kept items in its review. Restoring settings made the locations eligible for a fresh inspection. The fixture also exercised app removal, reset, undo, conflicting background helpers and a second installation. The helper exited and the fixture was removed. [Packaged checks](../../dist/native/Comparisons/886-887/live-inspection.json).

The complete Go suite passed across 30 tested packages. The app, discovery and cleanup packages also passed with the race detector. The native test run passed 71 cases, including protected presets, stale report handling, owner retirement and navigation back to an earlier inspection. These protection fixtures cover direct matches and folders containing literal protected paths. Build 888 also checks actual descendants matched by wildcard rules. [Nested-folder verification](native-folder-protect-patterns-888.md).

## Large reports

The native library builds and sorts the live outline off the main actor and verifies the request is still current before displaying it. Row titles and folder labels reuse a file URL with an explicit directory flag. Five paired runs alternated optimized executables built from the 886 and 887 sources. Each process built the same 4,096-row report nine times, checking every title, position, protection reason and the 3,584 eligible reset choices. Timing excludes the first construction per process. CPU and peak RSS cover the entire process, including verification.

| Median on Apple M2 Pro | 886 | 887 |
| --- | ---: | ---: |
| Build the live file outline | 46.0 ms | 31.9 ms |
| Process user CPU | 0.39 s | 0.30 s |
| Process system CPU, rounded by time(1) | 0.03 s | 0.00 s |
| Peak resident memory | 15.28 MiB | 14.81 MiB |

The allocation check reported zero leaked bytes after the nine constructions. This covers the outline workload. [Per-process samples](../../dist/native/Comparisons/886-887/live-list.json).

The helper now binds the selected rows and their review evidence together. A separate in-memory Go benchmark ran five times per size. Binding 16 choices took 6.49 µs before and 3.94 µs after. With 512 choices, the median fell from 574 to 115 µs and from 598 to 59 allocations per operation. These measurements exclude filesystem discovery and the checks performed before a move to Trash.

## Window navigation

The signed builds also completed 72 foreground actions with 128 generated apps, two measured launches per build and two circuits per launch. Every destination appeared with stable window bounds. The source and saved scan fingerprints matched, and each helper exited with its app. From the press to the first changed sample, Apps took 103 ms on 886 and 104 ms on 887. Returning to Library took 172 and 174 ms, respectively. Its last observed change took 772 and 766 ms. Left behind took 54 and 67 ms. The measured improvement in file preparation did not shorten the first visible Library transition. [Window timings and resource counters](../../dist/native/Comparisons/886-887/apps-pages.json.gz).
