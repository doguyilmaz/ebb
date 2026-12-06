# Measure when the saved Storage map starts loading

Build 649 adds three in-process timestamps for the saved dashboard. The first marks when the overview task group starts. The second marks when the main actor receives the map result. The third follows publication of the ready map. The existing view-mount timestamp then records SwiftUI `onAppear`.

The benchmark now runs in-process timing without polling Accessibility or WindowServer. In this mode the probe allows three seconds for the isolated app to report its milestones, then verifies the helper identity and shutdown. The reports record the app's own uptime timestamps. The observation window adds time to the test runner only. The same command can time both prepared apps when paired.

```sh
python3 scripts/native-launch-benchmark.py dist/native/Prepared/0.8.403-649/ebb.app \
  --scenario wide --app-timing --without-accessibility --runs 12
```

## Paired tests on a saved scan

Each comparison used twelve measured pairs and one warmup per build. The order alternated between pairs. Fresh app and helper processes opened matching 16,800-file APFS fixtures with two saved scans and warm OS caches on a Mac14,9 with macOS 26.7.1. Each batch used one common fixture for both apps. Comparisons below use the median of within-pair differences when describing a delta.

- **Publish as each read completes, 650.** With Accessibility polling, the delay from map receipt to publication fell by 0.13 ms. Connection-ready to map mount increased by 40.0 ms, ranging from +4.3 to +61.8 ms. All 12 pairs took longer. Most of the increase fell between task-group start and the main actor receiving the map result. That interval includes scheduling and cannot establish HTTP latency on its own. The 649 publication batch is retained.
- **Start overview reads from the connection owner, 652.** The original publication batch was restored for this comparison. With Accessibility polling the paired connection-to-map difference was +6.1 ms (−22.0 to +61.9). Without polling it was +1.0 ms (−7.8 to +19.3), with six faster and six slower runs. The quiet launch-to-map difference was +3.3 ms (−227.5 to +74.3), with five faster runs. The experiment was reverted. Intermediate prepared packages are available for comparison.

| Phase, no Accessibility or window polling | 649 median and range | 652 experiment median and range |
| --- | ---: | ---: |
| Connection ready to overview reads starting | 133.5 ms (125.2–152.7) | 136.7 ms (126.4–146.4) |
| Overview reads starting to map receipt | 16.9 ms (15.4–20.3) | 19.6 ms (15.2–23.6) |
| Map receipt to publication | 0.2 ms (0.1–0.2) | 0.2 ms (0.1–0.2) |
| Publication to map mount | 14.4 ms (13.1–16.3) | 15.3 ms (14.3–16.3) |
| Process launch to map mount | 442.4 ms (419.7–665.7) | 450.3 ms (421.1–498.9) |

The main interval to investigate sits between connection readiness and the start of the overview task group. It persisted without Accessibility or window queries. Profile the main thread within that interval before changing task scheduling again. Display presentation and frame pacing still need compositor measurements.

## Verification

Mounted tests check that the map is interactive with the age response held, then verify map identity, bounds and painted heading regions after release. The replacement-scan and true first-scan cases continue to exercise the existing visual handoff. The signed fixtures verify unchanged generated inputs, saved snapshots and owned helper exit in each benchmark. [Raw observations](native-overview-startup-649.json).

The retained source passed 53 focused tests. Prepared 649 passed strict signature verification and the five packaged bound-scan checks. Empty startup passed in the new polling-free mode. An initial 648 compatibility attempt missed an Accessibility milestone during concurrent builds. The serial retry passed with the original milestone set. Both Swift probe files type-checked together with Swift 6 and warnings treated as errors.
