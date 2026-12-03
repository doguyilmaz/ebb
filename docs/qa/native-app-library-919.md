# Choosing the right installation in Apps

Build 0.8.673 (919) keeps a selected installation, its icon and the authority to review its files together. On 918, clicking the second of two recorded installations with visually identical path spellings could select the first one. A regression test against 918 failed eleven assertions across row lookup, selection, review ownership, path search, hints and icon identity. This scenario uses controlled catalogue responses. The packaged helper was separately exercised with real application bundles in different owned directories.

## Library and removal review

The native list and icon grid index the original path bytes. Pasting a full recorded path finds that installation directly. Name and partial folder searches retain their ordinary case-insensitive behavior. Visually indistinguishable installations have stable numbered locations and expose their exact spelling in the row tooltip. Returning from a review whose installation disappeared leaves that destination unavailable.

An inspection response for a previously selected installation cannot populate the new panel or authorize its review. When a live report or saved scan lists distinct files under a visually identical path, both remain available to inspect. The app excludes those ambiguous targets from removal while independent files remain eligible. An app-role location that disagrees with the observed bundle is also kept. The exported live inventory attaches measurements to the matching application. The stored inspection observation retains its original evidence.

The saved-scan header now reports what the scan found for the selected app, including when it found no related files. That result sits next to the scan source, above the file list. The library was mounted at its minimum test size in light and dark appearances. The table selection test clicks the second recorded spelling and checks the selected path and its tooltip.

## Icon handling

Both the on-screen image cache and thumbnail cache have a 256-entry limit. Updating recency on a hit now moves one entry. Cache keys include the installation’s path spelling, bundle identifier and revision. The optimized microbenchmark used the actual presentation cache from each build, 256 prepared image requests, one shared small bitmap and 1,024 successful lookups per sample. Three alternating process pairs contributed 15 samples per build after warm-up. Median elapsed time was 31.80 ms on 918 and 1.02 ms on 919. This measures warm main-thread lookups. It excludes file reads, image decoding, table layout and display. [Raw samples](../../dist/native/Comparisons/918-919/icon-timing.json).

The cache ownership test verifies release on replacement, eviction and teardown. The macOS leaks tool reported zero leaked bytes at exit in the isolated warm-cache process. This probe covers the cache exercise. [Leaks report](../../dist/native/Comparisons/918-919/icon-leaks.log).

## Packaged operations

The sandboxed helper exercised another installed copy of the same app, shared and protected locations, configuration references, data-only reset, removal and Undo. The test verified the selected copy and restored fixture bytes. A second test attached the native store to a real isolated helper, observed a missing app, reviewed its files and undid the approved move. [Helper results](../../dist/native/Comparisons/918-919/helper.json) and [native store journey](../../dist/native/Comparisons/918-919/removed-helper.json).

## Foreground navigation and resources

The signed 918 and 919 packages alternated on macOS 26.7.1 with 128 fixture apps. Each had one warm-up and two measured fresh launches with warm OS caches. Each measured launch visited Apps, Updates, Library and Storage twice. The probe confirmed all 16 destinations per build and unchanged window bounds. Fixture fingerprints matched and each helper exited after quit.

| Median across four visits per destination | 918 | 919 |
| --- | ---: | ---: |
| Enter Apps, first visible content change | 97.4 ms | 97.7 ms |
| Enter Apps, last visible change during capture | 526.8 ms | 493.2 ms |
| Return from Updates to Library, first visible change | 69.8 ms | 61.9 ms |
| Return from Updates to Library, last visible change during capture | 139.0 ms | 128.7 ms |

The cache improvement did not materially change the first visible response on entering Apps in this sample. Late content updates on entry still warrant profiling. The last changed frame includes fresh results arriving in the window and cannot establish that the main thread stalled.

Back at Storage, four-second idle samples gave median app/helper physical footprints of 62.7/12.1 MiB on 918 and 62.4/11.6 MiB on 919. CPU time over that interval was 12.58/1.13 ms and 15.70/1.61 ms respectively. This short run cannot establish long-session memory behavior. [Per-launch navigation and resource counters](../../dist/native/Comparisons/918-919/navigation.json).

The final focused run passed 265 XCTest cases and 42 Swift Testing cases. The single fixture-gated XCTest was run separately against the packaged helper and passed, for 308 tests verified across the two runs. The two application appearances and their installation labels are available in the [native gallery](../../dist/native/Comparisons/918-919/apps.html).
