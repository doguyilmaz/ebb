# Protection in the saved Apps library

Build 0.8.635 (881) uses the current protection rules when opening application files from a saved disk scan. An app bundle can contain a protected item even while its separate preferences remain eligible for review. The inspector explains the reason on each kept location. The default selection, Reset app and the caches preset skip these locations.

A removal draft keeps the choices that are still eligible. Closing the detail pane, protecting a chosen file and subsequently lifting the rule cannot revive the earlier choice after the library has observed the change. If the bundle identifier or executable changes at the same path, an existing draft is cleared.

## Packaged checks

A sandboxed helper scanned one generated app, its cache and a separate preference file. After the scan, a Settings change protected the cache and the bundle's Info.plist. The saved Apps response marked the cache as protected by a rule and the bundle as containing a protected item. Submitting the two earlier data choices to the review endpoint produced a blocked cache and an eligible preference. Restoring the settings cleared the annotations on the same scan. Both saved scan files kept their original SHA-256 digests and all fixture files retained their contents. [Recorded checks](../../dist/native/Comparisons/880-881/saved-protection.json)

The live-inspection fixture separately passed its 18 checks, including removal, reset and undo in its disposable home. The focused native suites passed 134 XCTest cases and 32 Swift Testing cases. The complete Go suite and the race-enabled app, application discovery and cleanup suites passed. [Live inspection results](../../dist/native/Comparisons/880-881/live-inspection.json)

## Large file list

Two optimized Swift executables constructed the saved inventory for the same 4,096 preference files. Build 881 reuses the parsed path when classifying and labelling a row and supplies the directory flag when constructing file URLs. Resolving a row label needs no filesystem lookup. Each run checked the selected app, reset eligibility, first row, ordering and displayed location. Five paired runs alternated builds. Each process warmed up once and then constructed the list eight more times.

| Measurement | 880 | 881 |
| --- | ---: | ---: |
| Typical inventory construction | 76.6 ms | 27.7 ms |
| Process user CPU, nine constructions | 0.53 s | 0.26 s |
| Process system CPU, nine constructions | 0.16 s | <0.01 s |
| Peak resident memory | 13.83 MiB | 14.11 MiB |

Each runtime figure uses the median of five per-process results. Within each process, the reported construction time uses the lower middle of the eight timed samples. Peak RSS includes Swift and Foundation startup. [Raw paired observations](../../dist/native/Comparisons/880-881/inventory.json)

## Library window on the 128-app fixture

Two measured launches per signed build, after warm-up, made two circuits each through Apps and Storage. All 72 actions reached their destination labels in the foreground with the same window bounds. The source fingerprints matched, and each app's helper exited on quit.

| Destination | First visible change 880 → 881 | Last visible change 880 → 881 |
| --- | ---: | ---: |
| Apps | 108.4 → 98.0 ms | 586.4 → 559.1 ms |
| Library | 160.1 → 156.8 ms | 758.7 → 748.3 ms |
| Updates | 125.3 → 134.5 ms | 125.3 → 134.5 ms |
| Left behind | 60.7 → 48.8 ms | 60.7 → 48.8 ms |
| Storage | 83.5 → 99.3 ms | 83.5 → 99.3 ms |

Measured foreground Library latency is still about 157 ms. Updates and Storage took longer in this sample. Desktop CPU across two circuits went from 4.13 to 4.19 s and peak footprint from 65.38 to 65.27 MiB. Helper CPU went from 0.71 to 0.68 s. The large-list construction improvement above applies to saved app files. The foreground route also includes live inventory checks and presentation. [Per-action timings and resources](../../dist/native/Comparisons/880-881/apps-pages.json.gz)
