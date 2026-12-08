# Native system activity

## One workspace and one publication per reading

Build **0.8.226 /472** puts the four live graphs and process list in the shared ebb workspace frame. The primary network interface sits beside the network readings. The chart status distinguishes an unavailable source from one awaiting another reading, even if older values still form a line. Paused and failed views label the time of the last successful reading. Expanded graphs use the same frame.

| Before | After | Why |
| --- | --- | --- |
| Each sample published readings, history and phase separately | One publication provides the readings, graph data and live state together | The workspace sees the matching values in one update. |
| A short pause could connect the memory line across the unobserved interval | A new sampling session starts a separate line segment | The chart does not imply measurements were taken during the pause. |
| Older nonempty disk or network history could hide why the current value was absent | Current-source availability stays next to the values | Readings from the previous source remain available as history. |
| The reducer built a full display array and sorted it twice | Each pass keeps the highest 20 for CPU and memory as it reads the process measurements | Large process inventories need fewer ranking operations and temporary result entries. |

Mounted light and dark test views hold a 251-point process viewport at the declared minimum through normal, paused, failed and long-name states. The tests check that missing disk and network readings stay visible over previously populated charts. [Build 471](images/activity471-light.png), [build 472](images/activity472-light.png), [expanded chart](images/activity472-expanded-dark.png).

Four alternating pairs of optimized reducer-only runs used the same synthetic raw samples for each process count. Each run timed 245 warm reductions. The checksums of the ordered CPU and memory IDs matched. The test suite separately checks the full-sort order with ties and missing rates.

| Raw process count | Previous median | New median | Previous p95 | New p95 |
| --- | ---: | ---: | ---: | ---: |
| 512 | 89.8 µs | 90.0 µs | 100.0 µs | 101.1 µs |
| 4,096 | 783.1 µs | 651.4 µs | 854.0 µs | 713.8 µs |
| 16,384 | 3,388.7 µs | 2,622.1 µs | 3,725.1 µs | 2,882.9 µs |

The table reports medians of the four per-run summaries. These are warm calculation measurements and exclude access to macOS counters and UI drawing.

The foreground fixture used the current Swift UI and the exact helper from the prepared package. Pause held the displayed last-read time while the rank and chart changed. Resume published a new time. The initial run found an Escape shortcut that missed a chart without focused content. A replay then reproduced the process table keeping the CPU rank when a baseline yielded identical CPU and memory rows. The final shortcut attaches to the restore button, and the native table observes rank changes even when its rows compare equal. A mounted regression checks that the updated rank publishes the correct accessibility label and copy action.

Two final foreground replays passed 33 actions and checks each, including Storage → System activity, Pause, Memory ranking, expansion, Escape, Resume, navigation away and return. The full Swift run before the final two UI corrections passed 860 XCTest and 277 Swift Testing functions, with seven optional skips. All 32 focused System activity functions passed on the final source. The exact packaged helper passed the owned app-inspection, review and restore smoke suite.

The release native reader made 200 real samples on this arm64 Mac. The median was 2.86 ms and the 95th percentile was 5.02 ms with 1,038 readable processes of 1,316 listed. Process CPU measured 1.015× the independent `getrusage` result. Host send references remained 2, Mach port names 31 and open file descriptors 4. Whole-app frame timing, VoiceOver speech and lifetime allocation measurements remain open. Both prepared apps passed strict signature validation. Build 471's executable, helper and metadata fingerprints matched their saved values. The inactive build, fixture and render trees represented 1.69 GB of allocated blocks when removed.

## Initial native activity implementation

Implemented in the existing `feat/native-workspace` checkout on 2026-11-14. This adds a read-only native status workflow from the agreed free Mole CLI scope. It does not claim full reference parity or a general performance improvement.

## Behavior

**More → System activity**, Navigate, the command palette and **See what’s busy** open the same page. Existing pages and tasks remain; the new navigation case is appended so the first nine keyboard shortcuts keep their order. No scan or engine connection is required by the readings.

Four colored metric cards show whole-machine CPU, active/wired/compressed memory, reporting storage-driver read/write rates and the primary network interface’s download/upload rates. Any chart can expand inside the current pane; Escape restores the overview immediately. The CPU/memory axes stay at 0–100%; I/O chart bounds are explicit and shared by both series. Unknown intervals break paths. Legends and numeric values remain visible without relying on color.

The process list switches between the top 20 CPU or resident-memory consumers. PID plus process start time protects rate calculations against PID reuse. Whole-machine CPU is 0–100%; per-process CPU uses one core as 100%, so it may exceed 100%. The list says how many processes were readable and listed and discloses the collection limit. macOS can protect processes or a process can exit during collection. There are no kill-process or memory-purge controls.

Memory uses Foundation’s memory byte-count style, separately from decimal disk/network rates. “Active use” means active + wired + compressed pages, capped at physical memory. Speculative pages are already included in the free-page count. A compact native popover retains the individual quantities and swap use. This is **not** Activity Monitor’s memory pressure, nor a recommendation to clear RAM. Process memory is RSS; shared pages can be counted in multiple processes.

## Ownership and measurement

A dedicated Swift actor owns macOS API calls, counter reduction and process ranking. Main-actor work publishes one value snapshot and at most 120 scalar chart points covering four minutes. Polling is a structured page task, about two seconds between reads. Leaving the page, deactivating the app or pausing cancels it. The next session resets the baseline. Cancellation and a request identity reject late uncancelled completions.

Readers use `host_statistics`, `host_statistics64`, `IOBlockStorageDriver` statistics, SystemConfiguration’s primary-interface identity, 64-bit `NET_RT_IFLIST2` counters and bounded `libproc` reads. They execute no subprocess or shell and request no elevation. Only names/PIDs/start identity, CPU and resident-memory counters are retained for processes; no process arguments, environment or file contents are read. Only the primary-interface identity/name is retained from SystemConfiguration; network addresses are not retained, displayed or logged. Activity history is not persisted or sent over a web API.

Limits are explicit: at most 16,384 listed process slots by default (hard cap 65,536), a cooperative 250 ms process-collection budget checked between batches, at most 256 storage drivers, a 2 MiB route buffer and a 32-entry interface-name cache. These are resource bounds, not hard realtime guarantees for individual OS calls. Native handles/retained CF properties have scoped ownership. The reducer keeps one previous raw sample, not an accumulating process history.

Rates use measured monotonic elapsed time. The first sample, gaps over ten seconds, changed disk/interface identity and decreased I/O counters start a new baseline and show —. A missing source is distinguished from an available source awaiting a second reading. Network route parsing uses bounds checks and copies potentially unaligned message structures into aligned storage; its counters retain all 64 bits.

A controlled self-load exposed an important implementation detail **before shipping**: this arm64 host’s `proc_taskinfo` CPU totals use Mach ticks. The observed `125/3` timebase converts them to nanoseconds. The release reader is compared with independent `getrusage` CPU time; treating those values as nanoseconds would underreport dramatically. The conversion uses full-width multiplication/division with overflow rejection. Per-process CPU remains unknown in translated/Rosetta execution, where a virtualized caller timebase may disagree with host counters. This pass validates native arm64, not Rosetta or Intel behavior.

## Verification

All **208 XCTest + 29 Swift Testing functions** passed. A read-only native-reader smoke and exact-packaged-helper integration/handoff also passed; results are recorded in [the machine-readable record](native-system-activity.json). A new geometry assertion first failed in both appearances for the stale-data error state (196 points rather than the six-row minimum). After moving error details into the fixed heading, all four populated states preserve 233 points. The focused tests cover baseline/idle distinction, counter wrapping/reset and topology changes, invalid/gap intervals, 64-bit/unaligned/malformed route messages, bounded process ranking, PID reuse, multicore CPU, wide timebase arithmetic, bounded scalar history, cancellation, session replacement and scoped monitor teardown.

Sixteen nonvisible native component renders cover first/live/paused/unavailable/unavailable-with-last-data/long-name/expanded states in both appearances, plus memory breakdown. The 1112×704 content size corresponds to the current minimum workspace. The process scroll area must retain six row heights in normal/long-name/paused/unavailable-with-last-data fixtures. These are **component renders, not live app screenshots or interaction QA**. Retained examples: [light](native-system-activity-normal-light.png), [dark](native-system-activity-normal-dark.png), [expanded graph](native-system-activity-expanded-dark.png), [long name](native-system-activity-long-light.png), [memory breakdown](native-system-activity-memory-guide-dark.png), and the error layout [before](native-system-activity-stale-before-dark.png) / [after](native-system-activity-unavailable-stale-dark.png).

| Before | After | Why |
| --- | --- | --- |
| No native CPU, memory, I/O or process-status workflow | Four readable metric cards, bounded charts and a ranked process list | Diagnose current activity without turning cleanup into a “boost” claim |
| A first reading could be mistaken for zero activity | Explicit unknown rates until a valid interval exists | Zero now means a measured idle interval |
| The first draft’s segmented-picker label wrapped into several short lines | Visible CPU/Memory segments with a separate accessibility label | Preserve readable controls and room for process rows |
| Decimal storage formatting made a 16 GiB RAM fixture read as 17.18 GB installed | Foundation memory formatting for RAM/RSS; decimal I/O formatting remains | Match the quantity and native Mac expectations |
| Expanded I/O values stretched to opposite sides of a wide pane | A bounded value block above the expanded graph | Keep each label near its value |
| A failure message inserted below the new page reduced process height from 233 to 196 points | Fixed-height header warning with native detail popover; process height remains 233 points | A failed reading must not shift the layout or imply that retained data is live |
| Loading and unavailable sources shared misleading waiting text | Distinct starting, missing-source and failed-reading states | Explain whether another sample can actually produce a rate |

A release-reader run measures 200 samples and records median/p95/max duration, readable/listed process counts, host send-reference counts, Mach port-name counts and open file descriptors. It emits aggregate evidence only. Stable counts establish these bounded ownership checks, **not a whole-app zero-leak or frame-rate proof**. The final run read 765 of 1,010 listed processes without hitting the collection limit: median **1.91 ms**, p95 **2.66 ms**, maximum **2.99 ms**. Host send references stayed 2→2, Mach port names 31→31 and file descriptors 4→4. The self-load CPU ratio against `getrusage` was **1.0126**. These are this host’s readings, not a speedup comparison. The exact measurements are in the JSON record.

## Reference and validation limits

[Free Mole CLI](https://github.com/tw93/Mole/tree/4abf1058879572bb4c073685efc3572b552bf248) is the functional reference; no GPL source or scripts were imported or executed. Apple SDK headers for Mach VM statistics, libproc, route messages and IOKit were read locally. [Apple’s CPU usage guide](https://support.apple.com/guide/activity-monitor/view-cpu-activity-actmntr43452/mac) informs the total-capacity presentation. [Apple’s IOStorageFamily header](https://github.com/apple-oss-distributions/IOStorageFamily/blob/main/IOBlockStorageDriver.h) defines the cumulative storage statistic keys.

The computer-use host returned **“Sky Computer Use native pipe startup failed”**. Live clicking, scene activation/closing behavior, focus, native popover operation and motion timing therefore remain pending. Structured lifecycle tests and component renders do not close that gap. No whole-app Instruments/ASan pass, universal leak-free claim, security certification or Mac App Store readiness is asserted. Source review found no reason for new command execution, network endpoints or elevated privileges in this read-only feature; this is not a fresh complete security audit.

One final verification attempt failed with **No space left on device**. A retry uses one Swift build job; the package and integration-smoke scripts now accept a validated optional `EBB_NATIVE_BUILD_JOBS` so constrained machines can repeat it. After all jobs finished, the owned `macos/.build` tree (**453.8 MiB allocated**) and superseded temporary renders/probe scripts were removed. Existing comparison apps, the installed daemon, the private QA fixture and user data remain preserved.

DNS/Spotlight administration, app/package updates, reviewed app slimming, optional removed-app monitoring and an installed-service upgrade/rollback UX remain open in [the coverage ledger](../NATIVE-COVERAGE.md).
