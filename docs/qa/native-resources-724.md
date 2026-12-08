# Build 724 resource measurements

Prepared builds **0.8.477 /723** and **0.8.478 /724** ran on a Mac14,9 with 32 GiB RAM, macOS 26.7.1 and local APFS. The Mac was on battery power. The OS caches were warm after the warmups. The app and helper were fresh processes in each launch, and the monitor sampled their counters separately. The launch probe used generated files and distinct bundle identifiers for both staged apps. It verified the saved files and scan history afterward and checked that the helper exited after every app quit.

## Saved scan launch and idle resources

The same saved scan held 16,800 files and two snapshots. The display was asleep and the session locked, so this run used the app's internal milestones without Accessibility or window polling. It comprised three measured pairs with alternating order and one logged warmup per build.

| Metric | 723 | 724 |
| --- | ---: | ---: |
| Workspace mounted, median (range) | 574 ms (441–681) | 490 ms (436–665) |
| Folder map mounted, median (range) | 721 ms (602–866) | 631 ms (581–828) |
| Desktop idle CPU over 25 seconds | 99.45 ms | 94.22 ms |
| Desktop idle physical footprint | 40.30 MiB | 40.36 MiB |
| Desktop idle RSS | 106.50 MiB | 106.41 MiB |
| Desktop lifetime peak physical footprint | 57.99 MiB | 57.99 MiB |
| Helper idle CPU over 25 seconds | 2.69 ms | 1.85 ms |
| Helper idle physical footprint | 10.88 MiB | 11.20 MiB |
| Helper idle RSS | 21.42 MiB | 22.59 MiB |

Idle rows give the median across runs. The 25-second sample started about six seconds after launch. Desktop CPU during that interval averaged about 0.40% and 0.38% of one core on 723 and 724, respectively. In all six measured runs the desktop wrote 384 KiB in a single sample interval, 9–11 seconds into the idle sample. The helper reported zero disk bytes read or written during those idle samples. The workspace timing difference within each pair ranged from −138 ms to +49 ms. Those three pairs establish the observed range and leave a build-level speedup unproven.

A separate File Activity trace attached to the owned 724 process and reached its 22-second recording limit. It then exceeded the 60-second command deadline before saving an exportable trace. The write remains unattributed. A different pilot missed the helper record at the initial three-second check. The probe now continues checking the scoped record up to the normal startup deadline while leaving Accessibility polling off. A fresh signed warmup and measured smoke launch passed with the updated probe.

## Packaged helper workload

Each build completed six measured workloads across two alternating-order series with opposite starting orders. Each run scanned 55,032 files and 279 directories, refreshed the saved scan, verified 16 exact duplicate groups, reviewed the 16 extra copies, moved the approved copies to the fixture Trash and restored them. The harness checked the saved node fingerprint, exact reviewed paths, surviving keepers and restored content hashes. Both helpers used Go 1.26.11. The only byte differences in the 5,875,588-byte Mach-O text section fell inside the embedded Go build ID.

| Median across six runs per build | 723 | 724 |
| --- | ---: | ---: |
| Full scan and save | 473 ms | 588 ms |
| Scan CPU time | 0.47 s | 0.46 s |
| Peak scan physical footprint | 13.40 MiB | 12.26 MiB |
| Unchanged refresh | 375 ms | 741 ms |
| Exact duplicate search | 132 ms | 108 ms |
| Review all 16 extra copies | 12.87 ms | 19.36 ms |
| Move approved copies to fixture Trash | 84.46 ms | 73.49 ms |
| Restore one copy | 31.07 ms | 26.20 ms |

The median within-pair scan difference for 724 was +324 ms in the first series and −546 ms in the reversed series. The individual differences ranged from −744 ms to +1,290 ms. The elapsed times are sensitive to the series on this host, with similar scan CPU time and matching executable code. The run verifies the filesystem outcomes and leaves the timing variance unattributed.

## Foreground comparison

The attempted visible-window probes observed a window and its helper but received only the window title from Accessibility. The host reported a locked session and an inactive, sleeping main display. The probe now checks for an awake display and Accessibility access before staging an app or generating data. A locked-session rerun returned `displayUnavailable` before either step.

The Duplicates route creates four separate 768 × 512 PNG files with matching bytes, then asks the signed helper to create and verify one saved match with the four stamped paths. The fixture and its four image dimensions were verified independently. An awake session is still needed to verify the route's foreground actions and capture window-content observations. Physical frame cadence, visible and minimized-window idle behavior, real preview decode during repeated navigation, and allocation lifetime remain open.

[Raw samples and machine-code comparison](native-resources-724.json).
