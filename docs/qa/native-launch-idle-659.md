# Build 659 launch and short idle measurements

Five measured pairs followed one warmup per build. The order alternated. Both builds opened the same 16,800-file local APFS workspace with two saved scans, using fresh app and helper processes with warm OS caches. The Mac14,9 ran macOS 26.7.1 with 32 GiB RAM. It was on AC power at the start. Thermal conditions were sampled only before the run.

```sh
python3 scripts/native-launch-benchmark.py dist/native/Prepared/0.8.413-659/ebb.app \
  --against dist/native/Prepared/0.8.411-657/ebb.app \
  --scenario wide --idle-seconds 10 --runs 5
```

| Launch milestone, ms | 657 median (range) | 659 median (range) |
| --- | ---: | ---: |
| Window detected | 288 (229–310) | 273 (260–321) |
| Helper record detected | 349 (241–384) | 319 (296–353) |
| Workspace observed in Accessibility | 687 (498–833) | 628 (600–667) |
| Folder map observed in Accessibility | 766 (575–833) | 667 (600–880) |

Every milestone range overlaps. The median paired changes were +31 ms for the window, −76 ms for the workspace and +27 ms for the folder map. The direction varied within the pairs. The longest measured Accessibility read was 192 ms on 657 and 123 ms on 659. This sample leaves the launch difference inconclusive.

Idle sampling started three seconds after observing the folder map. CPU is user and system process time in a ten-second interval. Peak footprint covers the process lifetime including startup.

| Idle measurement | Desktop 657 → 659 | Helper 657 → 659 |
| --- | ---: | ---: |
| Median CPU time | 15.26 → 14.71 ms | 1.70 → 1.05 ms |
| Median resident memory | 114.83 → 115.08 MiB | 25.42 → 25.47 MiB |
| Median physical footprint | 39.31 → 39.36 MiB | 11.33 → 11.36 MiB |
| Highest observed peak footprint | 43.00 → 42.81 MiB | 11.70 → 11.47 MiB |
| Median interrupt wakeups | 8 → 8 | 35 → 22 |
| Highest attributed disk reads | 0 → 16 KiB | 0 → 0 KiB |

Idle attributed writes and package idle wakeups were zero for both processes in all measured runs. One baseline helper interval recorded 377 interrupt wakeups, with the cause unverified. Both app bundles occupied about 52 MiB on this volume. The input files and snapshots matched their initial fingerprints, and all twelve owned helpers exited afterward.

The probe covers startup and short idle after a saved scan. Sustained load, fresh scan and file-operation resource use, foreground presentation deadlines and retained allocations still require separate verification. [Raw samples](native-launch-idle-659.json).
