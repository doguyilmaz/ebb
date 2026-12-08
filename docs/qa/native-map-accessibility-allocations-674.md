# Disk-map allocation tracing by input path

The same prepared 673 app opened a generated 16,800-file saved scan in isolated processes. Each navigation run made 20 Storage–Browse round trips. The display capture verified the destination from visible page content after every action. The pointer driver posted mouse events at the two sidebar labels, identified in the initial window capture. Its process made no AX queries to the application. The AX driver located the sidebar buttons and invoked their Accessibility press actions. An idle control captured Storage at the same checkpoints. The recorded files and saved snapshots retained their fingerprints, and the helper exited after each run.

The process used `MallocStackLogging=lite`. `/usr/bin/leaks` was sampled on Storage before navigation, after five round trips and after twenty. Reports exclude allocation contents. Counts and bytes are the tool's reported unreachable allocations on this host. Allocation logging, capture and sampling add overhead to CPU and footprint observations.

| Build 673 run | Reported bytes, start → five → twenty | Grouped arrays through chart retirement at twenty |
| --- | ---: | ---: |
| Pointer 1 | 18,816 → 18,864 → 18,864 | 0 |
| Pointer 2 | 18,624 → 18,672 → 18,672 | 0 |
| Idle | 18,512 → 18,512 → 18,512 | 0 |
| AX press 1 | 18,704 → 113,696 → 401,104 | 3,221 |
| AX press 2 | 18,752 → 109,952 → 391,040 | 3,061 |

The AX runs included array allocations through `NSAccessibilityElement` deallocation and AppKit's observer teardown. The stacks show the native map retiring its virtual children while SwiftUI updated the view during the AX actions. Each pointer run added 48 reported bytes across all twenty round trips. Full VoiceOver behavior has separate verification scope.

## On-demand child experiment

The signed 674 trial materialized the native accessibility children when a client requested them and held them in Swift. It passed 92 focused XCTest cases and 35 Swift Testing cases. The branch-reading control located 14 matching branch buttons in Browse and 12 in Storage after each transition in both builds. The labels were read by a separate Accessibility client during ten round trips.

| Run | Reported bytes, start → five → end | Grouped arrays through chart retirement at end |
| --- | ---: | ---: |
| 673 AX press and branch reading, ten | 18,624 → 115,248 → 214,896 | 1,552 |
| 674 pointer, twenty | 18,464 → 18,512 → 18,512 | 0 |
| 674 AX press 1, twenty | 18,752 → 106,688 → 399,728 | 4,831 |
| 674 AX press 2, twenty | 18,624 → 112,944 → 398,832 | 4,823 |
| 674 AX press and branch reading, ten | 18,816 → 118,560 → 219,936 | 2,383 |

AppKit still requested the child arrays during the AX navigation sequence. The trial reproduced the reported buildup and was reverted. One 674 allocation sample logged a stack-unwind warning. Its repeat produced comparable total bytes and grouped stack counts. The growth occurs on the verified AX path and remains open. Each helper report attributed 48 bytes to a single allocation. Measured process counters and destinations are included in the raw report. The instrumented desktop footprint varied substantially, including on the stable pointer path, so the trace supports allocation attribution. Ordinary app resource measurements use the separate uninstrumented probe. [Raw observations](native-map-accessibility-allocations-674.json).

## Repeat the input-path control

Run the stored macOS probe with a prepared app. It accepts `pointer`, `ax`, `ax-tree` and `idle` trials and checks visible destinations, fixture integrity and helper exit. It requires a foreground desktop, Screen Recording permission and permission for the selected input mode. The probe stages an isolated signed copy and uses a generated saved scan.

```sh
rtk proxy python3 scripts/native-map-allocation-benchmark.py dist/native/Prepared/0.8.427-673/ebb.app
```

Use `--trial ax-tree:10` to read the disk-map branch buttons after each page change. The pointer path posts Quartz mouse input, with page identity checked by text recognition of the captured window. Physical mouse hardware and VoiceOver speech remain open.

The stored probe completed a separate two-round trip smoke for each mode on 673. Reported bytes increased by 48 for pointer, 40,496 for AX press and 39,168 for AX press with branch reading. The idle result held steady. The branch counts matched the longer run, and every process exited with the generated data intact.

The temporary build, isolated app copies, allocation reports and unused 674 trial bundle were removed after process exit. They occupied 2,601,373,696 allocated bytes. The retained 672 and 673 bundles kept all ten file fingerprints. Available space after cleanup was about 7.9 GiB.
