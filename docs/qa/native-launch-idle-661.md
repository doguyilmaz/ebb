# Build 661 launch and resource measurements

Five measured pairs followed one warmup per build. Alternating launches shared the same APFS fixture with 16,800 files and two saved scans. Each launch used a fresh desktop and helper with warm OS caches. The Mac14,9 had 32 GiB RAM, ran macOS 26.7.1, and used AC power. No thermal warnings were reported at the spot check.

```sh
python3 scripts/native-launch-benchmark.py dist/native/Prepared/0.8.415-661/ebb.app \
  --against dist/native/Prepared/0.8.414-660/ebb.app \
  --scenario wide --idle-seconds 10 --runs 5
```

| Launch milestone, ms | 660 median (range) | 661 median (range) |
| --- | ---: | ---: |
| Window detected | 246 (215–338) | 271 (216–300) |
| Helper record detected | 290 (252–409) | 334 (254–345) |
| Workspace observed in Accessibility | 577 (509–727) | 650 (511–681) |
| Folder map observed in Accessibility | 594 (509–727) | 650 (511–681) |

The observed ranges overlap at every milestone. Median paired changes were +11 ms to the window and +15 ms to both the workspace and the map. The largest observed Accessibility reads took 202 ms and 187 ms on 660 and 661. These five pairs leave the launch difference inconclusive.

Idle sampling started three seconds after the folder map was observed. CPU is user plus system process time over ten seconds. Peak footprint includes the entire process lifetime through the measurement.

| Idle measurement | Desktop 660 → 661 | Helper 660 → 661 |
| --- | ---: | ---: |
| Median CPU time | 13.33 → 14.62 ms | 0.59 → 0.91 ms |
| Median resident memory | 114.81 → 114.98 MiB | 24.88 → 25.08 MiB |
| Median physical footprint | 40.03 → 39.94 MiB | 10.75 → 10.89 MiB |
| Highest peak footprint | 42.52 → 42.31 MiB | 11.17 → 11.22 MiB |
| Median interrupt wakeups | 9 → 9 | 19 → 23 |
| Highest attributed disk reads | 16 → 16 KiB | 0 → 0 KiB |

Attributed writes and package idle wakeups were zero in all measured idle intervals. Each prepared app occupied about 52 MiB. All twelve helpers exited after quit. The source files and both snapshots matched their initial fingerprints. [Raw launch and idle observations](native-launch-idle-661.json).

## Idle after repeated page changes

Combining `--idle-seconds` and `--navigation-cycles` records idle counters in the same desktop and helper before and after the round trips. Each interval begins after a three-second settle. The probe checks both process start times across the two intervals and retains the raw counters. The foreground run uses the same wide saved-scan scenario on a 3440 × 1440, 60 Hz display with Reduce Motion disabled.

```sh
python3 scripts/native-launch-benchmark.py dist/native/Prepared/0.8.415-661/ebb.app \
  --against dist/native/Prepared/0.8.414-660/ebb.app \
  --scenario wide --navigation-cycles 5 --idle-seconds 5 --runs 3
```

Three measured pairs followed one warmup per build. All 60 measured page changes verified the expected selection and destination, found the app in the foreground at both ends and retained the same 1380 × 900 logical window bounds. The following timings run from the Accessibility press to the first changed ScreenCaptureKit sample. Each first-entry result summarizes three presses. The repeat results have 12 presses each.

| Page change, ms | 660 median (range) | 661 median (range) |
| --- | ---: | ---: |
| First Browse | 223.5 (208.4–232.9) | 225.8 (196.3–232.0) |
| Repeat Browse | 169.4 (147.4–191.3) | 165.9 (150.8–185.8) |
| First Storage return | 89.5 (86.3–92.6) | 95.2 (89.0–97.0) |
| Repeat Storage | 83.9 (75.3–101.1) | 91.2 (74.2–102.9) |

On first entry to Browse, the last changed sample arrived a median 258.7 ms after the press on 660 and 276.9 ms on 661. The ranges overlap. On repeat visits the first changed sample is also the last. The capture includes Accessibility action handling, and endpoint geometry misses motion between the endpoints. These measurements leave physical input, compositor deadlines and transient content geometry open.

| Five-second idle measurement | Desktop 660 before → after | Desktop 661 before → after | Helper 660 before → after | Helper 661 before → after |
| --- | ---: | ---: | ---: | ---: |
| Median CPU time, ms | 2.93 → 2.08 | 2.92 → 2.04 | 0.00 → 0.22 | 0.00 → 0.17 |
| Median resident memory, MiB | 118.21 → 135.39 | 117.98 → 134.98 | 25.64 → 25.95 | 25.08 → 25.50 |
| Median physical footprint, MiB | 41.09 → 54.81 | 40.94 → 54.47 | 11.50 → 11.89 | 11.09 → 11.52 |
| Highest lifetime peak footprint, MiB | 41.52 → 58.06 | 41.52 → 57.66 | 11.66 → 12.11 | 11.50 → 11.59 |
| Median interrupt wakeups | 3 → 0 | 3 → 0 | 0 → 5 | 0 → 5 |

Attributed reads, writes and package idle wakeups were zero in these idle intervals. In every measured launch, the desktop footprint after opening Browse was 13.34–13.93 MiB higher than the original settled Storage footprint. This is observable on both builds. The two intervals cover settled resource use, with allocation attribution and long-session retention still open. All eight helpers exited, and the files and both snapshots retained their fingerprints. [Raw page changes and idle intervals](native-navigation-idle-661.json).

Two more fresh launches of 661 completed 20 round trips each after a separate warmup. Their post-navigation desktop footprints were 55.10 and 55.35 MiB, compared with 54.36–54.50 MiB across the five-round-trip launches. Their increases from the pre-navigation samples were 14.25 and 14.41 MiB. Helper footprint grew by 0.55 and 0.16 MiB. All 80 measured actions retained their endpoint window geometry and foreground state. No attributed reads or writes occurred in the measured post-navigation idle intervals. All three helpers exited, and the fixture fingerprints matched. The 20-round-trip result shows less than 1 MiB of additional settled desktop footprint over the earlier runs. It compares distinct processes on the same fixture. Allocation stacks, a longer same-process trajectory and other pages remain open. [Raw longer run](native-navigation-endurance-661.json).

Both Swift probes type-check in Swift 6 with warnings treated as errors. The dual-interval report and original idle-only report were each validated against the prepared apps. The CLI still rejects navigation without a saved fixture and navigation combined with in-process startup timing.
