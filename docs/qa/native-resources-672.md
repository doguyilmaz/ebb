# Build 672 resource measurements

The comparison used prepared builds `0.8.425 /671` and `0.8.426 /672` on Mac14,9 with 32 GiB RAM, macOS 26.7.1 (25G241), local APFS and AC power. The machine reported no thermal or performance warning before the run. Fixtures used generated files and isolated application state. Processes were fresh and OS caches were warm after the warmups.

## Packaged helper

Each measured pair covered 55,032 files and 55,279 directories. Each helper ran a full scan and save, an unchanged refresh, an exact duplicate search, a review of 16 extras, a move to the fixture Trash and restores. The benchmark checked the saved node fingerprint across refresh, exact group and review membership, the kept files, and restored SHA-256 values. Both versions relisted 1,548 folders per refresh in this fixture and preserved the recorded nodes. The named machine-code symbols for ebb in the two helpers had identical sizes and bytes. Both used Go 1.26.11.

Ten measured pairs came from two separate fixture runs with opposite starting orders. Each run warmed up both helpers and alternated their order between pairs.

| Median | 671 | 672 |
| --- | ---: | ---: |
| Full scan and save | 1,156.1 ms | 1,124.6 ms |
| Files per second | 47,600 | 48,937 |
| Process CPU time | 3.45 s | 3.58 s |
| Peak RSS | 46.09 MiB | 45.45 MiB |
| Peak physical footprint | 31.01 MiB | 30.20 MiB |
| Unchanged refresh | 228.0 ms | 271.1 ms |
| Find 16 exact duplicate groups | 30.49 ms | 30.30 ms |
| Review 16 extras | 2.77 ms | 3.02 ms |
| Move 16 extras to fixture Trash | 33.27 ms | 32.42 ms |
| Restore one extra | 22.16 ms | 21.35 ms |

The paired scan difference changed direction between runs (+112.9 ms in the first, −36.5 ms in the second). Across both runs it ranged from −292.2 to +208.1 ms. The refresh paired median was +43.2 ms with a range of −115.9 to +356.2 ms. Timing varies widely on this fixture despite the matching engine code and verified results. `/usr/bin/time -lp` attributed zero block input and output operations in these warm scans. These counters measure block operations. Bytes read and written are recorded separately for the desktop idle samples below.

## Saved scan and desktop resources

Five measured pairs followed one warmup per build. Both applications opened the same 16,800-file saved scan with two recorded snapshots. Each process made five Storage–Browse round trips. All 100 measured page changes reached the intended destination, with the same window bounds and foreground state at both endpoints. Both processes exited after each run, and the generated files and saved snapshots retained their fingerprints.

| Foreground milestone, ms | 671 median (range) | 672 median (range) |
| --- | ---: | ---: |
| Window observed | 289.4 (265.3–321.8) | 343.8 (307.0–361.7) |
| Helper record observed | 343.5 (296.0–397.6) | 374.2 (339.8–391.4) |
| Saved workspace and folder map observed | 645.6 (599.5–783.5) | 691.5 (617.6–739.8) |
| First visible Browse change | 200.7 (198.7–231.6) | 214.1 (201.1–215.4) |
| Last observed change on first Browse entry | 235.9 (233.0–267.5) | 249.9 (228.4–250.6) |
| Repeat Browse | 161.8 (145.5–191.0) | 178.0 (151.1–193.2) |
| Repeat Storage | 86.5 (70.4–103.3) | 87.6 (78.0–106.6) |

The window appeared later in every foreground pair for 672. The median paired difference was +39.9 ms and the range was +25.7 to +62.9 ms. The saved workspace median paired difference was +16.6 ms with a range of −43.7 to +69.0 ms. These are external Accessibility and ScreenCaptureKit observations. Physical frame deadlines and transient content geometry remain unverified.

| Five seconds idle, before → after navigation | Desktop 671 | Desktop 672 | Helper 671 | Helper 672 |
| --- | ---: | ---: | ---: | ---: |
| Median CPU time, ms | 3.75 → 2.53 | 2.95 → 2.72 | 0.00 → 0.29 | 0.00 → 0.16 |
| Median RSS, MiB | 118.30 → 135.09 | 118.31 → 130.27 | 25.50 → 25.84 | 25.16 → 25.59 |
| Median physical footprint, MiB | 41.19 → 54.75 | 41.58 → 54.77 | 11.41 → 11.80 | 11.20 → 11.58 |
| Highest lifetime peak footprint, MiB | 41.64 → 58.02 | 41.98 → 58.05 | 11.59 → 12.02 | 11.56 → 11.92 |
| Median interrupt wakeups | 4 → 0 | 4 → 0 | 0 → 6 | 0 → 5 |

The desktop used a median 565.4 ms and 564.8 ms of CPU through the three-second startup settle on 671 and 672, respectively. The median settled physical footprint after navigation increased by 13.56 MiB and 13.23 MiB from the respective startup values. The short idle observations reported no attributed reads or writes. One reference desktop interval reported one package idle wakeup. Every other such count was zero. Leak attribution remains open in the [repeated chart allocation investigation](native-resources-665.md#allocation-tracing-after-20-round-trips).

Five additional pairs used the application’s startup milestones without Accessibility or window polling. The workspace mounted at a median 342.7 ms on 671 and 349.9 ms on 672. The paired difference was +3.6 ms (−32.6 to +62.6 ms). The folder-map medians were 458.1 and 474.3 ms, with a paired difference of +7.5 ms (−26.8 to +60.2 ms). The foreground delay remains visible in the external window observation. Its cause remains open. The 672 warmups were slower in both series (1,556.8 ms to the observed workspace and 1,475.2 ms to the internal mount on their respective first runs). Warmups are retained in the raw record and excluded from the measured summaries. Fresh-process startup with warm caches leaves first-install timing and cold OS caches to separate checks.

Both helper orders, foreground runs and the startup control are available. [Raw measurements](native-resources-672.json).

## Artifact cleanup

After the fixture, app and helper processes exited, the temporary build, test app and profiling workspace were removed. The directory had 15,674 files and 1,757,818,880 allocated bytes. The two prepared applications retained all ten file fingerprints, and available space after cleanup was about 10.0 GiB.
