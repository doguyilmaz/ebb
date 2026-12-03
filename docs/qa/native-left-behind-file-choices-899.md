# Choosing files after an app has gone

Build 0.8.653 (899) brings the Library’s file chooser to Apps → Left behind. On a checked app, **Choose files…** previews how many entries a preset would add or uncheck. **Use selection** updates the checkboxes. **Review selected files…** opens a separate Trash review. A new inspection or a change of app dismisses the earlier chooser.

App data covers eligible identifier-based or documented relationships. Name-only matches, launch helpers and browser host configurations need individual attention. Recent-document history has a separate choice when the inspection explicitly permits it. Where none of the files qualify, both the installed and historical detail views explain the result. A partial check and a complete check have distinct messages.

The historical app list, detail header and helper panel reuse a matching icon from the in-memory cache. A missing icon displays the app’s initial. These views issue no Finder icon read for an earlier app path. The header's reviewable byte total is calculated when preparing each inspection. At narrow widths, the current day's check shows its time. Older checks show their date. Hover or accessibility exposes the full timestamp.

## Native window checks

The detail fixture includes a long multilingual app name, a kept container, a preference and a cache. The native outline retained its geometry during refresh and recheck at 569 and 781 pt, in both appearances. The full workspace at 900 and 1,112 pt renders the current check time alongside both controls. The focused suites exercised 68 XCTest cases and 14 Swift Testing cases, including a late icon result after a cell switched to a historical entry. [Narrow detail](../../dist/native/Comparisons/898-899/detail-light.png), [narrow workspace](../../dist/native/Comparisons/898-899/workspace-dark.png) and [shared chooser fixture](../../dist/native/Comparisons/898-899/selection-light.png).

## Trash and Undo with the packaged helper

A native integration test ran the packaged helper in a generated home directory. After the watched app disappeared, its initial selection was empty. The app-data preset selected only its preference file. The resulting plan named that single path and required approval. The helper moved it to Trash and Undo restored its original bytes. The recent-document history and the launch-agent plist with unverified registration retained their original bytes. The test finished without creating a disk scan and removed its fixture after the helper exited. [Helper fingerprint and result](../../dist/native/Comparisons/898-899/helper-smoke.json).

## App navigation and process resources

The pointer driver alternated both packages against 128 generated applications. Each build had one warm-up and two measured launches, with two circuits per launch. All 72 measured clicks reached the intended destination with stable window bounds. The driver verified the source fingerprints and helper exit on each run.

| Median | 898 | 899 |
| --- | ---: | ---: |
| Apps | 98.9 ms | 93.1 ms |
| Library | 103.1 ms | 121.5 ms |
| Updates | 89.0 ms | 97.4 ms |
| Left behind | 43.3 ms | 50.9 ms |
| Return to Left behind | 61.0 ms | 50.9 ms |
| Desktop CPU per two circuits | 3.519 s | 3.769 s |
| Desktop physical footprint | 65.49 MiB | 65.61 MiB |
| Helper CPU per two circuits | 0.687 s | 0.697 s |
| Helper physical footprint | 12.68 MiB | 12.07 MiB |

Destination times run from a synthetic pointer click to the first observed workspace content change. The Left behind navigation fixture opens the watch welcome screen. The populated detail and chooser are covered separately by the native window and helper tests above. These timings do not establish a speedup for the populated detail or measure long-session leaks. [Raw navigation and resource samples](../../dist/native/Comparisons/898-899/apps-pointer.json.gz).
