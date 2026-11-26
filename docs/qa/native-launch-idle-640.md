# Signed ebb desktop and helper at idle

The launch benchmark can sample the desktop and helper after a saved workspace opens. Each optional idle interval starts three seconds after the folder map is found through macOS Accessibility. The probe then stops polling Accessibility and the window, and reads kernel process counters once per second.

```sh
python3 scripts/native-launch-benchmark.py dist/native/Prepared/0.8.394-640/ebb.app \
  --against dist/native/Prepared/0.8.393-639/ebb.app \
  --scenario small --scenario wide --idle-seconds 10 --runs 5
```

The 28-file and 16,800-file APFS fixtures each have two recorded scans. Both builds use the same fixture for each pair. The probe opens temporary, separately identified copies of the prepared apps in Demo with isolated state and assigned loopback ports. The signed helper bytes match the prepared package. The benchmark checks the fixture and scan file hashes and modification times, and verifies that each helper and its server record are gone after quit.

The report retains sampled resident memory and physical footprint, lifetime peak physical footprint through the last idle sample, and deltas for process CPU time, recorded wakeups and attributed disk I/O. CPU is the sum of user and system ticks for that process scaled by the host Mach timebase. RSS includes shared pages. The lifetime peak includes startup. [Apple process counter definitions](https://developer.apple.com/documentation/kernel/rusage_info_v4) and [Mach timebase conversion](https://developer.apple.com/documentation/kernel/mach_timebase_info_data_t).

The benchmark needs Accessibility access in a logged-in macOS session. It measures fresh processes with warm OS caches. Accessibility timestamps include observation time. Visible-window frame pacing, CPU after sustained navigation and retained allocations after closing still require separate measurements.

## Paired release measurements

Mac14,9, Apple Silicon, 32 GiB RAM and macOS 26.7.1. Five measured pairs followed one warmup per build and fixture. The recorded intervals lasted 9.987 to 10.004 seconds. Values show the median for **639 → 640**.

| Saved scan | Process | CPU in 10 s | Idle RSS | Idle physical footprint | Lifetime peak footprint |
| --- | --- | ---: | ---: | ---: | ---: |
| 28 files | Desktop | 19.45 → 19.22 ms | 114.81 → 114.77 MiB | 39.20 → 39.06 MiB | 41.17 → 41.16 MiB |
| 28 files | Helper | 0.69 → 0.71 ms | 21.98 → 21.91 MiB | 8.27 → 8.06 MiB | 8.27 → 8.08 MiB |
| 16,800 files | Desktop | 22.90 → 20.52 ms | 115.08 → 115.17 MiB | 39.42 → 39.67 MiB | 41.45 → 41.63 MiB |
| 16,800 files | Helper | 0.60 → 0.94 ms | 25.17 → 24.64 MiB | 11.24 → 10.95 MiB | 11.24 → 10.97 MiB |

Desktop CPU on 640 ranged from 18.16 to 21.12 ms for the small scan. Four wide runs ranged from 19.54 to 24.44 ms. One wide run recorded 303.10 ms of desktop CPU, 8.95 MiB of attributed reads, 448 KiB of writes and 268 interrupt wakeups during the idle interval. The reason for that burst is unverified. A longer wide-scan run with a process trace is the next check. Build 640 helper CPU ranged from 0.52 to 1.22 ms for the small scan and 0.65 to 3.30 ms for the wide scan.

The median Accessibility workspace milestone was 648 → 649 ms for the small scan and 577 → 636 ms for the wide scan. The build ranges overlap for both fixtures and an Accessibility read took as long as 208 ms. WindowServer observations show both builds expanding through slightly smaller bounds at launch and reaching 1,380 × 900 before the observed workspace milestone. This describes window bounds. The visible content transition and actual frame timing remain open.

All 24 launches passed the fixture and helper shutdown checks. The original packages' desktop, helper and metadata hashes matched after the run. The zero-idle empty-workspace check and a second check using the corrected sampler also passed.

The first paired capture labeled raw Mach ticks as nanoseconds. A controlled CPU interval returned 3.601 million raw ticks against 150.063 ms from `getrusage`. After applying this host's 125/3 timebase, an independent interval measured 150.045 ms against 150.057 ms. The report retains the original ticks with accurate field names and recomputes CPU deltas using the verified conversion. [Raw paired observations and distributions](native-launch-idle-640.json).
