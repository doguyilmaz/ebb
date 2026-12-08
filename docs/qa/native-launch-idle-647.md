# Signed builds 646 and 647 at launch and idle

Five measured pairs followed one warmup per build. The order alternated between pairs. Both builds opened the same generated 16,800-file APFS workspace with two saved scans. The Mac14,9 ran macOS 26.7.1 with 32 GiB RAM and AC power. Fresh desktop and helper processes ran with warm OS caches. Thermal state was not recorded.

```sh
python3 scripts/native-launch-benchmark.py dist/native/Prepared/0.8.401-647/ebb.app \
  --against dist/native/Prepared/0.8.400-646/ebb.app \
  --scenario wide --idle-seconds 10 --runs 5
```

| Launch milestone | 646 median and range | 647 median and range |
| --- | ---: | ---: |
| Window detected | 293 ms (237–382) | 336 ms (257–370) |
| Helper record detected | 337 ms (249–510) | 425 ms (272–540) |
| Workspace observed in Accessibility | 677 ms (565–962) | 832 ms (602–925) |
| Folder map observed in Accessibility | 746 ms (565–962) | 846 ms (636–925) |

The workspace milestone arrived later on 647 in three of five pairs. The ranges overlap, one Accessibility read took 170 ms, and the 646 warmup took 1,850 ms to expose the workspace. The sample leaves the startup difference open. A larger paired run with in-process milestones is needed to separate startup work from observation latency.

The idle interval started three seconds after the folder map was observed and lasted about ten seconds. CPU is process user and system time. Lifetime peak physical footprint includes startup.

| Process | CPU, median in 10 seconds | RSS, median | Physical footprint, median | Highest lifetime peak footprint |
| --- | ---: | ---: | ---: | ---: |
| Desktop, 646 → 647 | 17.69 → 19.05 ms | 114.70 → 114.64 MiB | 38.97 → 38.69 MiB | 42.30 → 41.84 MiB |
| Helper, 646 → 647 | 0.66 → 0.68 ms | 24.61 → 25.05 MiB | 10.88 → 10.99 MiB | 11.34 → 11.17 MiB |

Both processes recorded zero attributed idle writes on every run. Desktop reads reached 280 KiB on 646 and 16 KiB on 647. The helper recorded zero reads during the idle intervals. The median interrupt wakeup counts were 9 → 8 for the desktop and 26 → 21 for the helper. The fixture files and saved snapshots matched their original fingerprints, the helper and its server record were gone after all 12 launches, and both original packages passed strict signature verification.

This measurement covers saved-workspace launch and short idle. Sustained CPU and memory, frame pacing, leak attribution and actual scan or file operation time need their own measurements. [Raw samples](native-launch-idle-647.json).

The larger twelve-pair launch follow-up did not reproduce the startup difference. Build 648 now records startup phases inside the app. [Follow-up measurements](native-launch-timing-648.md).
