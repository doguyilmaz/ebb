# First visit to Duplicates

Build 886 presents Duplicates directly when the workspace selection changes. The comparison control, image inspection and other page transitions retain their own motion settings. A prior experiment on the same Mac isolated the effect of disabling the enclosing page animation. [Build 885 diagnostic](native-duplicate-entry-885.md#page-animation-experiment).

## Signed build comparison

Each build completed a warm-up followed by four measured launches, alternating execution order. The prepared desktop and its helper handled the same generated fixture with four matching photos and two saved scan snapshots. The driver clicked the actual sidebar control, returned once before opening previews, loaded both photos, changed the comparison copy and revisited the page. It verified 88 measured actions, both loaded preview roles, stable window bounds and foreground visibility. The source and snapshot fingerprints matched, and each app and helper exited.

| Median | 885 | 886 |
| --- | ---: | ---: |
| First visit, click to first changed workspace sample | 124.1 ms | 100.2 ms |
| First visit, click to last changed workspace sample | 292.2 ms | 242.7 ms |
| Return before opening previews | 155.4 ms | 152.2 ms |
| Return with previews restored | 137.9 ms | 139.3 ms |
| Desktop CPU across 11 actions per launch | 1.66 s | 1.59 s |
| Desktop physical footprint after the last action | 69.0 MiB | 67.9 MiB |

The first changed sample improved by 24 ms and the final first-visit change by 49 ms. Repeated entries remained in roughly the same range. The captured pixel grid covers the workspace interior, excludes the sidebar and pointer, and cannot measure physical display latency. The footprint values describe the end of these short runs and do not establish long-session leak behavior. [Raw timings, frame deltas and process counters](../../dist/native/Comparisons/885-886/navigation.json).
