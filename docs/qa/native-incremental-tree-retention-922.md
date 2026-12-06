# Repeated incremental scans

Build 0.8.676 (922) removes superseded file records before an incremental result is published. Previously, relisting a directory detached its individual file records and wrote new ones. Compaction ran only if a directory disappeared. The directory listing could look correct while each subsequent save and working copy included all the old records.

Opening a previous v3 snapshot now counts the children linked to their own parents. Healthy snapshots keep their existing IDs. A snapshot with superseded leaves is compacted in memory. Opening it does not rewrite the saved file. The next normal save writes the compact tree. Tests cover a surviving shared-data group, directory ancestry, an invalid sibling cycle and the original gzip checksum check.

## Bound APFS scan

The fixture on an M2 Pro running macOS 26.7.1 held 12,144 files. Sixty-four directories held 96 files each. One directory held 6,000. The scan used a one-byte storage threshold so each small test file occupied an individual tree record. Twelve updates each copied the published tree, relisted one bound directory, saved the result and reopened it. The root allocation, logical size, unique size and file count were checked on each reopen. The final visible paths, kinds, allocation, unique sizes and counts were compared with the first scan.

Five paired trials per folder alternated the order of the old and new executables. The table reports medians. Peak RSS and CPU cover the whole isolated Go test process, including the initial scan, verification and snapshot decoding. Update + save times exclude verification and decoding. [Per-cycle data and chart](../../dist/native/Comparisons/921-922/results.html).

| Measurement | 6,000 files, 921 | 6,000 files, 922 | 96 files, 921 | 96 files, 922 |
| --- | ---: | ---: | ---: | ---: |
| Arena records after 12 updates | 84,210 | 12,210 | 13,362 | 12,210 |
| Retained arena capacity | 8.60 MiB | 1.06 MiB | 1.36 MiB | 1.06 MiB |
| Compressed snapshot | 727,904 B | 81,900 B | 94,984 B | 81,900 B |
| Update + save, twelfth cycle | 50.96 ms | 29.74 ms | 4.66 ms | 4.53 ms |
| Update + save, sum of 12 cycles | 513.58 ms | 384.51 ms | 52.40 ms | 55.42 ms |
| Peak process RSS | 50.77 MiB | 27.59 MiB | 25.92 MiB | 27.31 MiB |
| Process CPU | 0.81 s | 0.58 s | 0.25 s | 0.25 s |

The smaller relisting pays for rebuilding the live arena on each update. Its twelve-cycle elapsed time increased by 3.02 ms and its peak RSS increased by 1.39 MiB. A separate healthy 121,201-record snapshot took 21.72 ms to load in 921 and 22.21 ms in 922, using sixteen post-warm-up reads per version. System-volume scans, UI navigation and cloud providers were outside these measurements.

## Correctness and packaged replay

The regression failed against the earlier code after a single file rename, retaining 13 nodes for 12 live paths. It now checks four copy, refresh, save and reload cycles with the default storage threshold. An actual 727,914-byte snapshot generated with pre-fix production code reopened with 12,210 nodes and matched a fresh scan. Existing round-trip tests also compare IDs and node metadata for healthy snapshots.

The full Go suite passed across 30 tested packages. The tree and walk packages passed with the race detector. Both signed release helpers also refreshed a folder through the native location-selection and scan endpoints after five real filesystem changes plus warm-up. Every measured scan saw one changed directory, the exact changed allocation and matching file counts and bytes. The checks used temporary sandbox homes. Scheduling and journal delivery affected the end-to-end timings. [Signed-helper observations](../../dist/native/Comparisons/921-922/signed.json).

## Native page navigation

A separate foreground recording used 128 fixture apps, one warm-up launch and one measured launch with two trips through Clean up, Apps and Storage. An earlier attempt lost foreground focus to Chrome and was discarded. Every destination in the measured launch passed the content checks and the window bounds stayed fixed. The two entries into Apps showed their first observed content change after 59 and 164 ms. The last observed changes were at 340 and 744 ms. The corresponding first/last readings for Clean up were 163/163 and 111/111 ms, and for Storage 120/218 and 103/237 ms.

During the 6.59 s covering the two trips, the desktop process consumed 2.62 CPU-seconds and the helper 0.40. Window sampling and Accessibility checks were active. These figures establish that content in Apps can keep changing late in the transition. They do not identify which view caused the change, establish a frame stall or measure the effect of the scanner fix on navigation. [Foreground and process samples](../../dist/native/Comparisons/921-922/navigation.json).
