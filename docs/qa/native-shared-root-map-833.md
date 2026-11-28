# A shared root map for Storage and Browse

Build **0.8.587 / 833** reads the detailed map for the saved root once and uses it in Storage and the first Browse view. Both sections request the same depth-four, 250-node chart projection. A ready Storage map can supply only its own saved root. A different folder, a retry and a forced refresh still read their own map, and scan invalidation retires the shared result.

The saved 16,800-file fixture returned 100 nodes for the earlier Storage request and 250 for both forms of the detailed request. The response path stayed equal to the saved root. At the narrower light window and the default dark window, the signed versions both opened the same saved root from the Storage control. The captured workflow retained its window bounds and passed file/snapshot checks and owned helper shutdown.

The mounted regressions check one root request, the same native view and geometry through first entry, the previous root remaining interactive during a held child read, and a fresh tree after invalidation. A response for a different path is rejected. Browse can still read the saved location independently after that failure. The existing tests keep the map/list interaction and scan replacement coverage.

The first runtime benchmark exposed a limit in its startup Accessibility traversal. The richer chart could exhaust the read budget before the surrounding Storage controls were inspected. Startup readiness has a separate bounded read budget for the larger chart. Destination and interaction checks keep their original budget. The signed frame comparison uses the same probe for both builds.

## First entry using only pointer input

Each signed build made two fresh six-round-trip runs on its own copy of the same wide fixture. Optical verification checks the destination after the timing interval. These runs collect no Accessibility reads or allocation reports. There were 48 verified Storage/Browse transitions across both builds.

| Browse measurement | 832 median and range | 833 median and range |
| --- | ---: | ---: |
| First material change, first entry | 180.1 ms (171.1–189.0) | 189.9 ms (173.8–206.0) |
| Final material change, first entry | 233.0 ms (222.8–243.2) | 189.9 ms (173.8–206.0) |
| First material change, repeat entry | 106.3 ms (102.6–122.4) | 101.9 ms (95.1–120.5) |

Both first-entry runs on 832 had two material changes. Both on 833 had one. The initial response ranges overlap, and the measured last material frame comes a median of 43.1 ms earlier. All repeat visits showed one material change. All 779 captured Browse frames retain their respective window geometry. The median capture delivery delay was under 0.5 ms on each build.

The pair of 12-action pointer routes used 1,271–1,314 ms desktop CPU on 832, and 1,243–1,272 ms on 833. Desktop physical footprint peaked at 54.77–57.09 MiB on 832 and 54.94–57.38 MiB on 833. These are short-run resource observations with lifetime peaks, including startup.

## Paired chart navigation

Four alternating wide runs per build verified 80 measured navigation actions after warm-up. All reached their destinations and preserved the captured window bounds. On first Browse entry, the median last material frame moved from 214.1 ms (204.8–215.3) to 161.4 ms (146.8–196.7). The first-frame ranges overlap. The baseline recorded 4, 2, 3 and 3 material samples. The candidate recorded 1, 2, 1 and 1. This route uses Accessibility presses for top-level controls and pointer input inside charts. It captures sampled workspace pixels through WindowServer. Physical display presentation and frame times during free scrolling or resize remain open.

## Storage startup

Launches alternated with the same saved fixtures. Both apps emitted mount timestamps without the Accessibility walker. The initial four wide runs per build were variable. The Storage map mounted at a median of 447.7 ms on 832 (432.8–695.3), and 541.2 ms on 833 (432.4–714.2). The initial small-fixture medians were 438.2 and 451.8 ms, with overlapping ranges. The wide candidate's map response included one 157.7 ms outlier. In the five-pair wide recheck below, the same phase took 13.4–16.4 ms on 833. The initial wide slowdown did not recur in that series. These launches used established OS caches after one warm-up per build.

| Wide recheck, five pairs | 832 median and range | 833 median and range |
| --- | ---: | ---: |
| First WindowServer window | 235.7 ms (216.9–325.9) | 229.4 ms (206.1–241.6) |
| Workspace mounted | 329.8 ms (317.3–563.5) | 318.8 ms (302.7–330.3) |
| Map mounted | 442.4 ms (433.1–699.4) | 440.4 ms (424.5–450.5) |
| Overview group start to map response | 13.5 ms (10.9–15.6) | 14.3 ms (13.4–16.4) |
| Map ready to mounted | 13.4 ms (12.9–15.5) | 14.1 ms (12.8–14.4) |

## Tests

The focused run passed all 30 Browse first-entry regressions, the Storage layout and startup checks, and 33 Swift Testing cases. One broader Removed Apps layout case reported an invalid transition during the first run and passed in isolation. All seven packaged-helper checks passed, covering bound scans, saved-source replacement, exact duplicate matching and reviewed file behavior. The candidate passed strict bundle-signature verification.

The [local comparison](../../dist/native/Comparisons/832-833/shared-root-map.html) contains both appearances, the captured frame timings and the launch series. [Comparison catalogue](native-comparison-catalog.md).
