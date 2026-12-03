# Switching exact duplicate matches · 0.8.689 (935)

A user can leave a copy in place in one match and continue comparing other matches. The review footer formerly recounted every path in the edited match whenever the selection changed. Build 935 reuses the footer totals and included rows while the review draft and displayed projection are current. Installing a filtered or replacement result discards the cached calculation. A pending search with no visible rows shows an empty scope. Choosing a different keeper recalculates the scope even if both copies use the same number of bytes.

## Native selection and layout

The control uses the Exact Duplicates pane from commit `f02dcd1` (934). The candidate uses the current pane. Both link to the same optimized native dependencies and run in separate processes on this Mac. An AppKit window displays three matches. One has 32,768 copies, with one copy explicitly left in place. The driver selects the two smaller matches alternately through the native table. Each selection must reach the requested group, show its two copies, retain the exclusion and preserve the rail’s frame.

Three launches per version in alternating order, with 24 measured selections after two warm-ups on each launch. Per-process medians are summarized by their median. The upper-tail statistic uses the nearest-rank 95th percentile within each process.

| Measurement | 934 pane | 935 pane |
| --- | ---: | ---: |
| Selection through synchronous layout | 23.16 ms | 20.01 ms |
| Main-thread CPU over that interval | 23.14 ms | 20.01 ms |
| 95th percentile selection through layout | 25.18 ms | 21.63 ms |
| Process peak resident memory | 83.70 MiB | 83.75 MiB |

This measures the native pane with a prepared result. It excludes file hashing, physical input delivery, display refresh and the cost of first opening the large match. These runs do not establish a memory improvement. [Raw per-selection samples](../../dist/native/Comparisons/934-935/mounted.json) · [Native navigation fixture](../../dist/native/Comparisons/934-935/navigation.swift).

## Review totals and limits

Across five alternating pairs of 100 selection changes, the median main-thread CPU for updating the review totals alone was 188.97 ms with the old calculation and 0.55 ms with reuse. Both paths verified the same bytes, excluded-copy count and included matches on every selection. An equal-size keeper change, skipped match, replacement search, empty loading state and cleared search checked correct invalidation. The combined seven focused Release suites passed 62 distinct tests, including the separately enabled keeper benchmark.

Another mounted test selected the 8,192-copy match itself three times from a two-copy match. The large selection and synchronous layout consumed 48.2–53.9 ms of main-thread CPU. The expected copy count, prior exclusion and fixed rail frame were verified each time. Opening the wide outline still takes multiple frame intervals; the footer improvement is only one part of that interaction.

Apple’s at-exit leaks scan on 400 selection changes reported 286 allocations (18,624 bytes) under three NSXPCConnection cycles on the candidate. The control reported 382 allocations (24,896 bytes) under four such cycles. The reported root allocation stacks go through App Intents and LinkServices. The tool reported restricted process visibility in both runs. This does not settle app-wide leaks. [Review, outline and leak observations](../../dist/native/Comparisons/934-935/checks.json).

The prepared 935 application also completed a saved-scan launch in isolation. On the measured launch its workspace mounted at 373.7 ms and its map appeared at 510.3 ms. The window was observed, the source fingerprints matched and the helper exited after each quit. A separate foreground pointer replay could see the window title only; macOS reported the console session was locked. The foreground probe now reports that condition before starting a run. Physical pointer navigation and presented frames for this candidate remain unverified. [Packaged launch observations](../../dist/native/Comparisons/934-935/launch.json).
