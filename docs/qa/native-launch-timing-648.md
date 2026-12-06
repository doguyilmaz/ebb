# In-process startup timing

Prepared build 648 can record startup milestones on the same monotonic uptime clock as the launch probe. The benchmark opts in for the first app with `--app-timing`. The app reports each milestone once per process to the probe's captured output. It reports names and times only. The probe checks that the milestones are ordered, within the measured process lifetime and appropriate for a saved or empty workspace.

```sh
python3 scripts/native-launch-benchmark.py dist/native/Prepared/0.8.402-648/ebb.app \
  --against dist/native/Prepared/0.8.402-648/ebb.app --scenario wide --app-timing --runs 12
```

The second copy of 648 is the timing-disabled control. Twelve measured pairs followed one warmup per copy. Each run launched a fresh app and helper with warm OS caches and opened the same APFS fixture with 16,800 files and two recorded scans. The host was a Mac14,9 with 32 GiB RAM and macOS 26.7.1. The tool retains Accessibility and WindowServer observations alongside app milestones.

| Startup phase in build 648 | Median and range |
| --- | ---: |
| Process launch to app initialization | 10.0 ms (8.7–11.5) |
| App initialization to connection start | 228.9 ms (212.0–261.6) |
| Connect to the packaged engine | 75.2 ms (31.9–88.8) |
| Request and decode initial status | 2.6 ms (2.0–10.9) |
| Apply status and publish connection | 16.6 ms (11.9–30.3) |
| Mount the workspace after connection | 57.9 ms (50.4–62.4) |
| Mount the saved folder map after the workspace | 138.3 ms (125.8–156.5) |

The largest measured intervals were before connection started and between workspace and folder map mounting. The latter includes asynchronous data reads, the initial publication batch and SwiftUI mounting. The [overview loader](../../macos/Sources/EbbDesktop/EbbStore+overview.swift) can hold an available map for up to 120 ms while the initial capacity, findings and age reads finish. Time map response and publication separately before changing that policy, and verify the existing stable-layout behavior. A trace without concurrent Accessibility traversal can help attribute both startup intervals. SwiftUI `onAppear` records mounting. The frame's presentation time needs a display or compositor measurement.

The within-pair workspace observation difference with timing enabled on 648 was +5.9 ms at the median, with individual pairs spanning −56.4 to +91.5 ms. The ranges overlap. The largest Accessibility read took 198 ms. These samples characterize variation under this probe and leave instrumentation overhead unresolved.

## Follow-up for builds 646 and 647

The previous five-pair run observed a 155 ms difference between the workspace medians. Twelve additional pairs used the two original prepared packages and the same saved-scan fixture size. The 646 observations ranged from 490 to 557 ms and the 647 observations from 499 to 591 ms. The median of the twelve within-pair differences was −0.3 ms, with six slower and six faster observations on 647. The earlier difference did not reproduce in this run. Both older packages predate the in-process markers. [Previous run](native-launch-idle-647.md).

## Verification

The empty and small saved-workspace smoke run verified the milestone sets. The wide runs preserved the fixture files and saved snapshots and shut down all owned helpers across 56 launches, including warmups and smoke. The three original prepared packages passed strict signature verification. The probe type-checked with Swift 6 and warnings treated as errors. [Raw samples](native-launch-timing-648.json).

The full native suite passed 1,071 XCTest and 327 Swift Testing tests, with seven optional XCTest fixtures skipped. A separate run against the packaged 648 helper verified bound scans, rescan, recorded identity, refusal of a location replacement and recovery through a fresh selection.
