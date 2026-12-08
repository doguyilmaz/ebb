# Returning to the app library

Build 0.8.654 (900) retains a complete native folder observation while moving between the tabs in Apps. Opening an observation always requests a catalogue read to cover changes since the previous read. Build 899 reopened the observation on every return, which incurred a full metadata read even for an unchanged library.

The retained observation can accept a change while Updates or Left behind is visible. The catalogue read waits until Library is active and eligible. Leaving Apps drains the observation. Returning to Library retries unavailable roots and failed observations. The selected app still receives its own fresh file inspection on entry. The library row and detail share the same result label when every file is kept.

## Verification

A mounted Library used a generated folder feed and a request-counting transport. Opening Library issued one catalogue read. Switching to Updates and back with unchanged folders added zero. A later folder event while Left behind was open appeared in Library on return, bringing the total to two reads. The same test verified the original native listing survived the unchanged return and that the observation drained on leaving Apps.

A response held across a tab round trip preserved the previous catalogue and left the invalidation pending. Other cases cover a newer explicit page reload, incomplete results, reconnects, missing roots, draining a prior watcher before opening another, and the removal inspection starting again on entry.

The affected desktop suites passed 67 XCTest and 40 Swift Testing cases. Five additional runtime cases exercised FSEvents over generated locations, including a bundle change, stream teardown and unavailable roots.

## Disk use of the comparison archive

All 219 indexed retired Native bundles were closed and repacked with transparent filesystem compression. The allocated size of their regular files fell from 11.82 GiB to 4.92 GiB, reclaiming 6.89 GiB. Before exchanging each bundle, its indexed hashes, complete file contents, permissions, ownership, modification times, ACLs and visible extended attributes were checked. Its local code signature was verified before and after the exchange. The latest five prepared builds retain normal storage. All 240 Finder shortcuts and 215 pairs resolved. [Allocation by build](../../dist/native/Comparisons/899-900/archive-allocation.json).

An isolated comparison copy of build 894 launched twice with both executables explicitly verified as compressed. It reopened the saved workspace and its helper exited after each run. Timing comparisons expand both apps before measuring. [Launch check](../../dist/native/Comparisons/899-900/archive-launch.json).

## Navigation in the prepared apps

The focused pointer route goes from Storage to Apps, opens Updates, returns directly to Library, then goes back to Storage. The generated home includes all three observed locations and 128 applications. A second route also leaves Apps through the sidebar and omits Desktop and Downloads. That exercises the fallback for an incomplete watch. Each pair alternated builds across three measured launches per build after a warm-up. The focused route did three circuits per launch and the sidebar route did two. All 180 measured pointer actions reached the intended destination with stable window bounds. The helper exited and the saved fixture retained its fingerprints after every run.

| Route and median | 899 | 900 |
| --- | ---: | ---: |
| Direct tab return, first Library content change | 83.8 ms | 84.6 ms |
| Direct tab return, desktop CPU per run | 3.442 s | 3.358 s |
| Direct tab return, helper CPU per run | 1.046 s | 0.922 s |
| Direct tab return, desktop physical footprint | 64.72 MiB | 64.67 MiB |
| Direct tab return, helper physical footprint | 12.22 MiB | 12.77 MiB |
| Sidebar route, first Library content change | 98.3 ms | 111.1 ms |
| Sidebar route, desktop CPU per run | 3.508 s | 3.548 s |
| Sidebar route, helper CPU per run | 0.737 s | 0.696 s |
| Sidebar route, desktop physical footprint | 65.30 MiB | 65.37 MiB |
| Sidebar route, helper physical footprint | 12.59 MiB | 12.71 MiB |

Times measure the interval between a synthetic click and the first observed workspace content change. They include drawing and do not identify which work used the CPU. The mounted request-counting test isolates the redundant metadata read. [Direct tab samples](../../dist/native/Comparisons/899-900/tabs.json.gz) and [sidebar route samples](../../dist/native/Comparisons/899-900/pointer.json.gz).

Across the nine direct returns per build, first content change ranged from 59.7 to 105.1 ms on 899 and 55.1 to 97.7 ms on 900. The medians differ by less than 1 ms. The longer sidebar route was slower at its median on 900 and its samples also overlapped. Overall navigation smoothness remains open.

The helper’s metadata catalogue benchmark used 64 generated app bundles and warm filesystem caches. Across three samples of 20 catalogue reads each on the M2 Pro, an individual read took 3.41–4.26 ms and allocated 1.19–1.22 MB on average. These figures describe a helper read in isolation. [Go benchmark output](../../dist/native/Comparisons/899-900/catalogue-bench.txt).
