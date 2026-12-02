# Reading application metadata on build 866

The helper now opens each app’s metadata directory once for its Info.plist lookup, read and identity check. It verifies that the opened directory matches the observed location and checks the original path again after reading. The bounded buffer includes one extra byte to detect a growing file. The helper continues to read the file and verify the catalogue when a selection is inspected.

## Packaged helper

In 15 alternating measured pairs after warm-up, each library contained 128 generated bundles. The selected app had a verified helper and a separate uncertain service reference. Every inspection returned the expected measured and kept locations. The requests ran against local, independently owned fixture helpers with warm filesystem caches.

| Median | 865 | 866 |
| --- | ---: | ---: |
| Catalogue request, wall time | 13.8 ms | 11.8 ms |
| Catalogue request, helper CPU | 44.0 ms | 37.0 ms |
| Selected app inspection, wall time | 70.0 ms | 67.3 ms |
| Selected app inspection, helper CPU | 191.8 ms | 164.5 ms |
| Physical footprint immediately after inspection | 11.0 MiB | 13.6 MiB |

The full inspection includes file measurement, relation discovery and revalidation. The post-inspection footprint is higher in this workload. The 64-app Go benchmark also allocated roughly 1% more bytes per catalogue in the preliminary candidate. These samples do not establish lower memory use. [Paired helper measurements](../../dist/native/Comparisons/865-866/helper.json) · [Benchmark](../../scripts/native-launch-agent-discovery-benchmark.py).

## Visible Apps navigation

Both locally signed packages ran three measured launches after warm-up. Each launch made three Storage → Clean up → Apps → Storage trips. All 54 destinations passed the foreground, accessibility and geometry checks, including exactly 128 apps and Harbor 000. The two packages used the same generated scan. The source files, bundle metadata and saved scan records retained their hashes and modification times, and the owned helper exited after each launch.

| Median | 865 | 866 |
| --- | ---: | ---: |
| First visit to Apps, last material pixel change | 377 ms | 389 ms |
| Return visit, first material change | 164 ms | 162 ms |
| Return visit, last material change | 309 ms | 311 ms |
| Three circuits, desktop CPU | 2,753 ms | 2,789 ms |
| Three circuits, helper CPU | 770 ms | 679 ms |
| Lifetime peak physical footprint, desktop | 65.0 MiB | 66.0 MiB |
| Lifetime peak physical footprint, helper | 12.3 MiB | 12.3 MiB |

The helper used less CPU. Foreground settling time showed no improvement. A last material change is the last observed difference above 24 in a sampled RGB channel during the 650 ms window. The measurement includes visible status changes and does not identify the first moment the inspector accepts input. [Frame and process samples](../../dist/native/Comparisons/865-866/review-pages.json.gz) · [Route and fixture](native-review-page-timing-865.md).

All 30 Go packages with tests passed. The apps package also passed with the race detector. Regression cases cover replacement of the metadata directory during reading, file growth and truncation, and an unchanged 1 MiB file at the permitted limit. The signed helper passed 18 fixture checks including exact app identity, shared files remaining kept, a changed registration invalidating review, reset, removal and Undo. [Package tests](../../dist/native/Comparisons/865-866/final-tests.log) · [Race detection](../../dist/native/Comparisons/865-866/final-race.log) · [Signed helper checks](../../dist/native/Comparisons/865-866/smoke.json).
