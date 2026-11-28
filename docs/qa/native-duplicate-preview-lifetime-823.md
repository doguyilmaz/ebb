# Separate preview memory from navigation and observation

Build **0.8.577 / 823** opened a generated 32-file saved scan with four identical 768 × 512 PNGs. Each 20-cycle run started new desktop and helper processes from the same locally signed package. The probe used the WindowServer image to verify Storage, the exact comparison and both rendered previews when applicable. A round trip went from Storage to Exact Copies and back. The two loaded photos were the same throughout each fixed-pair run. The helper exited on every completed run and the saved scan, duplicate result and source fingerprints matched.

Keyboard navigation and pointer clicks opened the workspace and previews without Accessibility queries. In the Accessibility navigation trials, the probe also verified the Accessibility labels after each transition. The observation-only control selected Exact Copies once and read its tree 40 times, without loading previews or leaving the page. The idle control captured Storage on an equivalent schedule. The memory checkpoints used process counters without stack logging. The settled sample was taken ten seconds after the last cycle.

| 823 run | Before route | Cycle 1 | Cycle 5 | Cycle 20 | Settled physical footprint |
| --- | ---: | ---: | ---: | ---: | ---: |
| Idle on Storage | 42.74 | 42.74 | 42.63 | 47.16 | 46.80 MiB |
| Navigate with keyboard, previews closed | 40.20 | 53.80 | 55.00 | 55.78 | 55.47 MiB |
| Navigate with input events, previews open 1 | 40.49 | 63.55 | 65.81 | 65.81 | 65.84 MiB |
| Observe the Accessibility tree, previews closed | 55.08 | 55.97 | 55.92 | 61.16 | 60.97 MiB |
| Navigate with Accessibility, previews closed | 40.24 | 53.50 | 54.64 | 55.70 | 55.69 MiB |
| Navigate with Accessibility, previews open 1 | 40.24 | 63.53 | 64.84 | 61.56 | 61.59 MiB |
| Navigate with input events, previews open 2 | 40.11 | 63.13 | 65.25 | 65.56 | 65.56 MiB |
| Navigate with Accessibility, previews open 2 | 39.88 | 66.53 | 68.13 | 74.28 | 74.34 MiB |

The fixed-pair previews settle about 10 MiB above the run that opens the same comparison without loading photos. Between cycles 5 and 20, the two input-event preview runs rose 0.00 and 0.31 MiB. The Accessibility preview runs moved by −3.28 and +6.16 MiB. Both the idle and observation-only control also rose late in their runs. These results separate first-load cost from the later footprint changes and show why a single Accessibility-driven run cannot attribute the later change to preview retention.

A separate 823 replay ran the original 822 resource route. This uses Accessibility without screen capture, opens a third photo, and alternates the active comparison copy. Both measured 20-cycle launches again rose late. Physical footprint from cycle 5 to 20 rose by 5.75 and 3.58 MiB, with settled measurements of 72.14 and 72.17 MiB. That route's additional copy switching and different observation path remain relevant to the multi-MiB increase.

Two additional 823 runs used only keyboard and pointer events to alternate the copy and open the third photo. Each run completed 63 verified actions across 20 cycles. WindowServer captures and text recognition verified the displayed photo and pane. Cycle 5 to 20 growth was 0.53 and 6.03 MiB, settling at 70.92 and 77.53 MiB. The larger late change can occur in the switching route without Accessibility queries. Its allocation cause remains unverified.

## Allocation ownership

Separate 823 runs used `MallocStackLogging=lite`, `/usr/bin/leaks`, `heap` and `vmmap`. They exercised input-event previews, Accessibility-driven previews and same-page Accessibility observation. These instruments change the process footprint. The memory comparison above uses launches without stack logging or heap inspection.

After returning to Storage, both traced preview runs reported exactly two `NSBitmapImageRep` instances. Neither heap report showed a live `DuplicatePreviewState` or `DuplicateImageInspectionView`. These counts agree with the two rendered photos held in the existing workspace cache and the retired inspection views. The observation-only run held two preview states for the mounted empty cards and zero `NSBitmapImageRep` instances at both checkpoints.

The input-event preview route reported 18,320 unreachable bytes initially and 24,464 after 20 round trips. It added 119 array roots with `NSSegmentedControl._setWindow` and AppKit's Accessibility observer teardown in the allocation stack. These totaled about 5.6 KiB. The Accessibility-driven preview route added 117 roots on that same path. It also exposed a larger set of SwiftUI/AppKit teardown roots. The same-page observation run held at 18,960 reported bytes from start to finish. These records distinguish the segmented-control teardown from bitmap caching and the larger footprint variation.

## Duplicates selectors in build 824

Build **0.8.578 / 824** uses ebb’s native SwiftUI buttons for the Duplicates comparison mode, minimum size and file type selectors. Each group has an Accessibility label and identifies the selected button. Left and Right move focus and make the selection inside the group. The comparison, size thresholds and result filters use the same bindings as before.

The signed app passed pointer and keyboard replays in light and dark. Each replay switched between Exact copies, Similar images and Similar PDFs, filtered out and restored the PNG match, and verified that choosing 100 MB and then 1 MiB requests a new search. The focused Swift run executed 238 XCTest cases with four conditional skips and no failures, plus three passing Swift Testing cases. Swift 6 type checking with the macOS 12.0 target and warnings as errors passed for the selector and its styles.

The paired allocation trace repeated each fixed-pair route for 20 round trips. Both 824 runs retired the inspection view and preview state and returned to Storage with two cached bitmaps. The seven packaged-helper checks passed for selected-location scans, exact comparison, review/discard, replacement refusal and recovery.

| Matched route | 823 → 824 selector teardown roots at settle | 823 reported unreachable bytes, before → settled | 824 reported unreachable bytes, before → settled |
| --- | ---: | ---: | ---: |
| Preview with input events | 119 → 0 | 18,320 → 24,464 | 18,816 → 18,816 |
| Preview with Accessibility queries | 117 → 0 | 18,752 → 189,904 | 18,816 → 201,456 |

The Accessibility route still accumulates framework teardown allocations. With one traced pair per route, total Accessibility allocation differences cannot establish a trend. The uninstrumented multi-MiB growth on the three-photo route is still unexplained, and 824 has no matched physical-footprint claim. Spoken VoiceOver and physical presentation were outside this replay.

[Selector screenshots and allocation comparison](../../dist/native/Comparisons/823-824/preview-allocation.html) · [Uninstrumented controls](../../dist/native/Comparisons/823-824/controls-823.json) · [Original-route replay](../../dist/native/Comparisons/823-824/replay-823.json) · [Input-event copy switching](../../dist/native/Comparisons/823-824/switch-controls-823.json) · [Allocation checkpoints](../../dist/native/Comparisons/823-824/allocation-summary.json) · [Packaged-helper checks](../../dist/native/Comparisons/823-824/helper-checks.txt) · [Finder comparison](<../../dist/Compare Apps/05 Önce ve sonra/823-824>)
