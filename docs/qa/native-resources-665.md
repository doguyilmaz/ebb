# Build 665 resource measurements

Paired runs compared the prepared `0.8.418 /664` and `0.8.419 /665` builds on a Mac14,9 with 32 GiB RAM and macOS 26.7.1 (25G241). The machine reported AC power and no thermal or performance warning before the runs. Each run used generated files and isolated state. Both binaries had warm OS caches and fresh processes.

## Scan and reviewed file operations

Five measured pairs followed one warmup per helper. Each full scan covered 55,032 files across 55,279 directories on APFS. The timed stages that followed used the regular loopback API of a fresh helper with the saved scan.

| Median | 664 | 665 |
| --- | ---: | ---: |
| Full scan and save | 960.5 ms | 963.6 ms |
| Files per second | 57,295 | 57,113 |
| Process CPU time | 3.86 s | 3.87 s |
| Peak RSS | 45.03 MiB | 44.34 MiB |
| Peak physical footprint | 28.74 MiB | 29.00 MiB |
| Unchanged refresh | 206.2 ms | 205.3 ms |
| Find 16 exact duplicate groups | 22.7 ms | 26.6 ms |
| Review 16 extras | 2.56 ms | 2.53 ms |
| Move 16 extras to fixture Trash | 31.5 ms | 29.9 ms |
| Restore one extra | 20.5 ms | 19.0 ms |

Full scan and save ranged from 937.1 to 1,116.9 ms on 664 and 941.3 to 1,083.4 ms on 665. The median paired change was −10.1 ms and the spread was −64.7 to +26.4 ms. These runs give a warm APFS baseline with inconclusive performance differences. `/usr/bin/time -lp` attributed zero block input/output operations to each scan. Those operation counts do not measure disk I/O bytes.

Each run matched expected scan totals with no reported read problems. Every incremental refresh preserved its saved nodes. Both builds found the same 16 exact copy pairs, verified the review targets and receipts, kept the original keepers and restored the extra copies with their original SHA-256. This check used isolated Trash and local APFS. Cold caches, other storage types and native Finder Trash have separate acceptance scope. [Raw scan and file-operation measurements](native-scan-workload-665.json).

## Opening a saved scan and switching pages

Five measured pairs followed one warmup on each build. An isolated foreground desktop launched against two saved snapshots of the same 16,800-file APFS source. Each run did five Storage–Browse round trips. Window and workspace observations include the time spent in the external Accessibility probe.

| Milestone, ms | 664 median (range) | 665 median (range) |
| --- | ---: | ---: |
| Window detected | 292.0 (266.5–300.5) | 300.1 (285.0–319.3) |
| Helper record detected | 314.4 (293.9–377.7) | 363.4 (335.1–482.2) |
| Workspace and folder map observed | 657.5 (600.1–674.0) | 668.5 (617.9–821.0) |
| First visible Browse change | 237.8 (211.9–252.0) | 198.9 (189.9–233.7) |
| Last observed change on first Browse entry | 254.4 (230.5–303.4) | 235.3 (227.1–270.4) |
| Repeat Browse | 168.3 (149.0–187.6) | 170.8 (149.9–188.3) |
| Repeat Storage | 87.9 (74.1–108.4) | 87.4 (75.8–131.6) |

The workspace’s median paired difference was +48.5 ms (−54.4 to +147.0 ms). In these samples the helper record tended to arrive later on 665. All 100 measured page changes reached the intended destination and kept the same logical window bounds and foreground state at both endpoints. The page timings measure the first changed ScreenCaptureKit sample after the Accessibility action. They leave physical input, compositor deadlines and transient content geometry unverified.

| Five-second idle measurement | Desktop 664 before → after | Desktop 665 before → after | Helper 664 before → after | Helper 665 before → after |
| --- | ---: | ---: | ---: | ---: |
| Median CPU time, ms | 2.88 → 2.10 | 2.64 → 2.09 | 0.00 → 0.27 | 0.00 → 0.20 |
| Median RSS, MiB | 118.11 → 135.00 | 117.98 → 134.92 | 25.08 → 25.34 | 25.16 → 25.42 |
| Median physical footprint, MiB | 40.77 → 53.83 | 40.98 → 53.77 | 11.02 → 11.39 | 11.06 → 11.42 |
| Highest lifetime peak footprint, MiB | 41.81 → 57.39 | 41.50 → 57.24 | 11.24 → 11.52 | 11.39 → 11.52 |
| Median interrupt wakeups | 3 → 0 | 3 → 0 | 0 → 6 | 0 → 6 |

The desktop used a median 549.6 ms and 555.6 ms of CPU through the first three-second settle on 664 and 665, respectively. On 665, the settled desktop footprint rose by a median of 12.74 MiB after navigation. Neither process incurred attributed writes or package idle wakeups in the idle intervals. One reference helper interval read 64 KiB. No other measured idle interval showed attributed reads. Both bundles occupied about 52 MiB. All twelve helpers exited after quit, and the generated files and saved snapshots kept their fingerprints. [Raw foreground and idle measurements](native-launch-idle-665.json).

Five additional pairs used internal timestamps with no Accessibility or window polling. The workspace mounted at a median 306.5 ms on 664 and 311.0 ms on 665, with a median paired difference of +4.1 ms. The folder map mounted at a median 422.2 ms and 427.7 ms, with a median paired difference of +1.0 ms. Both paired ranges included zero. The larger foreground observation gap did not reproduce in this control. [Raw internal launch timings](native-startup-665.json).

## Allocation tracing after 20 round trips

Two isolated 665 processes, including the warmup, were traced separately with `MallocStackLogging=lite`. The launch probe captured `/usr/bin/leaks -quiet -readonlyContent PID` after the saved scan settled and again after 20 Storage–Browse round trips. The helper was checked after navigation. Memory instrumentation and Accessibility observation affect these runs, so their timings serve only as diagnostics.

| Measure | Warmup | Repeat |
| --- | ---: | ---: |
| Desktop reported bytes, before → after | 18,816 → 403,296 | 19,056 → 407,376 |
| Desktop reported blocks, before → after | 290 → 8,300 | 293 → 8,383 |
| Root array stacks through `DiskMapNSView.retireAccessibility`, before → after | 0 → 3,034 | 0 → 3,199 |
| Helper reported bytes after navigation | 48 | 48 |

Both pre-navigation desktop checks already showed three AppIntents/LinkServices XPC roots. The post-navigation report also shows arrays created through AppKit accessibility teardown and attribute handling. The map stacks include `setInteractive` and AppKit associated-object replacement during the Accessibility action. The helper’s one XPC date object is allocated from the Go runtime initialization path. Physical input, full VoiceOver use and other windows have separate acceptance scope.

Two experiments kept the chart’s accessible children in Swift and provided them through AppKit’s getter. The second also disabled each retired element immediately and deferred its release to a later main-actor turn. Both passed signature checks, exposed branch buttons to a separate Accessibility client, and completed forty recorded page changes per run. The deferred implementation passed 71 focused chart tests, including queued and retained actions from an earlier map. Neither experiment showed a consistent reduction in reported desktop allocations. Both were reverted.

| Allocation report | Warmup bytes, before → after | Repeat bytes, before → after |
| --- | ---: | ---: |
| 665 production | 18,816 → 403,296 | 19,056 → 407,376 |
| 666 getter experiment | 12,784 → 402,880 | 12,720 → 389,856 |
| 667 deferred release experiment | 19,008 → 407,328 | 19,056 → 407,328 |

The getter is documented for custom AppKit views that expose virtual children. The trace still allocated arrays when AppKit destroyed retired elements outside its child-property setter. [Apple’s AppKit accessibility integration guide](https://developer.apple.com/documentation/accessibility/integrating-accessibility-into-your-app).

A control attempted targeted keyboard shortcuts and pointer events without querying the Accessibility tree during the page changes. The capture did not observe the first Browse content change, so that run supplies no unobserved navigation or leak result. A successful physical-input control and VoiceOver replay are still needed to establish when the allocation growth occurs.
