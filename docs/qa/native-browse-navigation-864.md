# Opening a folder with cleanup findings

On an M2 Pro running macOS 26.7.1, build 0.8.617 (863) repeatedly examined the same cleanup targets while producing Browse rows. A profile of the desktop also showed AppKit measuring the empty title of each new row checkbox twice before the row assigned its frame. Build 0.8.618 (864) addresses both costs.

## Packaged helper

Both signed helpers reopened the same APFS scan. Its 1,750 generated projects each contained a package manifest and a populated `node_modules` directory. Their modification dates caused ebb's stale-project detector to produce one finding with 1,750 targets. Sixty-four payload files also qualified for Large Files. The probe checked every response field against 863, including row order, findings and protection metadata. It also verified the SHA-256 hashes, identities and modification times of all 3,500 input files and both saved scan files.

| Request | 863 wall time | 864 wall time | 863 helper CPU | 864 helper CPU |
| --- | ---: | ---: | ---: | ---: |
| Live list, all 1,750 rows | 76.0 ms | 9.1 ms | 148.7 ms | 10.4 ms |
| Live list, first 120 rows | 8.3 ms | 3.2 ms | 14.4 ms | 4.2 ms |
| Saved list, all 1,750 rows | 85.7 ms | 5.0 ms | 175.3 ms | 4.7 ms |
| Saved list, first 120 rows | 6.2 ms | 0.9 ms | 12.0 ms | 0.8 ms |
| Search, 200 matches | 8.1 ms | 1.3 ms | 15.6 ms | 1.3 ms |
| Large Files, 64 matches | 6.8 ms | 0.8 ms | 14.0 ms | 0.8 ms |
| Details of one project | 3.76 ms | 3.64 ms | 4.14 ms | 3.53 ms |
| Open a two-entry directory | 0.58 ms | 0.55 ms | 0.78 ms | 0.75 ms |

Four pairs alternated the order of fresh helper processes. Each process warmed every endpoint and made five measured requests per endpoint. The table uses the median of the four per-process results. CPU includes all helper threads. [Ordered response digests, process identities, raw timings and memory](../../dist/native/Comparisons/863-864/queries.json).

Each response now associates findings with its recorded rows using one snapshot. The saved list reads only the requested child IDs. Expanding live small files still checks every stored name, including siblings beyond the displayed limit. An in-process benchmark with 1,750 exact targets reduced allocated bytes for the full saved list from 1.19 MiB to 0.59 MiB per request. Run `go test ./internal/app -run '^$' -bench BenchmarkListingWithFindings -benchmem` to reproduce that workload. [Paired allocation measurements](../../dist/native/Comparisons/863-864/allocations.txt).

Regression tests cover case and Unicode spelling, component boundaries, repeated targets, multiple findings on a row, cancellation, and replacement of the scan's findings between requests. A file discovered only in the live directory receives protection metadata. Only recorded rows carry saved finding IDs. File details still explain a finding on a containing folder. [Path matching and listing tests](../../internal/app/item_findings_test.go).

## Packaged desktop

The probe opened Browse → List, activated the 1,750-project folder, waited for its first correct row, and went back to its parent. Each executable completed six new app sessions with four trips per session. The three executables ran in all six possible orders. The middle column uses a temporary 864 build with the final helper and the previous checkbox implementation. The timer for entering the folder includes finding and pressing its native open button and polling the accessibility tree.

| Median | 863 | Helper change only | Final 864 |
| --- | ---: | ---: | ---: |
| Enter folder, 24 visits | 193.7 ms | 134.4 ms | 137.3 ms |
| First entry in a new app session | 208.4 ms | 179.6 ms | 166.9 ms |
| Return to parent | 73.6 ms | 72.8 ms | 69.6 ms |
| Desktop CPU over four round trips | 816 ms | 807 ms | 755 ms |
| Helper CPU over four round trips | 681 ms | 57 ms | 55 ms |
| Desktop physical footprint three seconds later | 64.5 MiB | 65.5 MiB | 66.4 MiB |
| Helper physical footprint three seconds later | 14.6 MiB | 12.9 MiB | 12.4 MiB |

Most of the folder-entry improvement came from the helper. The checkbox change reduced desktop CPU and first-entry latency in this sample. Its median across all folder entries was 2.9 ms higher than the helper-only candidate. Signed executable hashes, individual trips and both processes' memory peaks are recorded for each session. [Navigation and resource samples](../../dist/native/Comparisons/863-864/navigation.json) · [Native accessibility probe](../../dist/native/Comparisons/863-864/BrowseProjects.swift).

In a separate run of 60 folder round trips, the final desktop used 71.7 MiB after trip 10, 72.8 MiB after trip 30 and 73.0 MiB after trip 60. It settled at 69.2 MiB after ten seconds. The helper used 13.8 MiB at trips 30 and 60. A five-second main-thread sample during the run found no calls to the titled checkbox factory. The earlier sample had captured both calls to AppKit's title-sizing routine. [Trip-by-trip memory and sampled stacks](../../dist/native/Comparisons/863-864/extended-browse.json).

## Native controls

The file list, Cleanup and Apps now construct their fixed-size row checkboxes as AppKit switch buttons. In alternating batches, 300 controls took a median of 209.2 ms with the previous initializer and 12.6 ms with the new one. All twelve renders matched the original pixels across light and dark appearances, enabled and disabled controls, and the off, on and mixed states. Each of the twelve reference renders had a distinct image digest. The mounted XCTest exercises the production row controls. The packaged-app probe also reads the published checkbox role and uses the accessibility press action to select and clear a named project. [Raster and control measurements](../../dist/native/Comparisons/863-864/checkboxes.json) · [Native table tests](../../macos/Tests/EbbDesktopTests/NativeTableTests.swift).

In an 850 × 440 window, the native table materialized at most eight of 5,000 file rows during 240 scroll steps. A jump to row 4,999 showed the expected filename. The median of five processes' 95th-percentile layout times was 1.47 ms per step. A separate ScreenCaptureKit run on the final signed app observed the first visible content change 157 ms after opening Browse and 83 ms after returning to Storage in a small saved scan. Both destinations were verified with unchanged, unobscured window bounds. Two earlier capture attempts lost foreground ownership and were excluded. [Mounted scrolling](../../dist/native/Comparisons/863-864/scroll.json) · [Window capture](../../dist/native/Comparisons/863-864/frames.json).

Apple's `leaks` reported 18,768 and 18,816 bytes at exit for a mounted 5,000-file scrolling table. A control window hosting a single SwiftUI label reported 18,640 and 18,704 bytes. The reported root stacks in both processes led to App Intents creating XPC connections. These runs cover mounting, scrolling and closing a table. [Root stacks and counts](../../dist/native/Comparisons/863-864/leaks.json).

## Other workflows

Each signed build also completed six Storage → Duplicates → comparison → Storage trips after warm-up. Desktop CPU over the route was 3.56 s on 863 and 3.59 s on 864. Settled desktop physical footprint was 77.6 and 77.5 MiB respectively. The probe verified the comparison preview on each visit and sampled both processes after returning to Storage. [Per-trip observations](../../dist/native/Comparisons/863-864/duplicates.json).

The release passed 1,284 XCTest cases including eight exercised separately with their opt-in fixtures, and 384 Swift Testing cases. All 30 Go packages with tests passed. Focused race checks covered the file queries, tree order and server integration. The native smoke flows exercised reviewed Trash and exact-byte Undo, protected targets, folder selection, absent-app data, photo and PDF comparison, helper ownership and shutdown. Deep signature verification and the comparison catalog passed. Extended use on personal libraries and physical presentation timing there remain open. [Verification record](../../dist/native/Comparisons/863-864/verification.json).
