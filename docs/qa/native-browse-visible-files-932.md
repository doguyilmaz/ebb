# First visible file in Browse · build 932

The foreground probe reads the generated file names in ScreenCaptureKit frames with Vision. It starts at the sidebar pointer event and records the first observed frame containing a name such as `Recording 0000.txt`. It first verifies that the Storage baseline has no such name. Recognition runs after capture, on copies of the name column from changed workspace frames. This measures visible file text independently of the footer, Accessibility response time or window creation. Capture samples limit its time resolution.

Four measured launches per build alternated after warm-up on Mac14,9, macOS 26.7.1. Each launch opened Browse twice, scrolled its 2,000-entry list and returned to Storage. All 32 destinations and 16 visible-file observations succeeded. Window bounds held, return scroll positions matched, the helper exited each time and fixture fingerprints matched. The opt-in full-window-resolution probe incurs observation overhead. [Navigation samples](../../dist/native/Comparisons/931-932/navigation.json).

| Median measurement | 931 | 932 |
| --- | ---: | ---: |
| First Browse click until a file name was visible | 182.8 ms | 185.6 ms |
| Repeat Browse click until a file name was visible | 110.2 ms | 114.2 ms |
| Desktop CPU over both round trips | 703.4 ms | 706.7 ms |
| Desktop physical footprint sampled during the route | 61.0 MiB | 61.3 MiB |

File names took about 0.18 seconds to appear on the first visit in both packages. The measured navigation and scroll route shows no user-visible speedup. The next measurement should separate delivery of the click, request start, response readiness and native table presentation on the same clock.

The engine now reuses the parent directory's cloud-location classification where every descendant has the same result. Direct children of an undecided provider boundary, differently displayed firmlinks and invalid strings retain individual checks. Sync-root evidence from the tree, protection rules and mounted-volume checks still apply.

The release-matched Go sources were also tested with `BenchmarkWideDirectory/stored/many5000` on local APFS. The benchmark returns 5,000 results from 12,000 stored folders and 1,200 files with mixed-case and multilingual names. Four alternating batches per build used 30 reads each. Median allocation per call was 6.49 MiB and 5.47 MiB respectively, with 51791 and 46193 allocations. Median time was 33.43 and 29.15 ms. Host load varied during the trials. The allocation change is more consistent than the elapsed time. [Raw engine trials and UI summary](../../dist/native/Comparisons/931-932/measurements.json).

The full Go suite and race tests for clean and app passed. The general and directory-scoped location checks agree on the tested case and Unicode variants, cloud roots, sibling prefixes, data-volume aliases and unrelated paths. Existing real-directory tests check both scanned and folded rows. Wider live provider coverage and first-entry UI latency remain open.

To repeat the foreground test, set `EBB_QA_BROWSE_ROW_TIMING=1` and run `scripts/native-launch-benchmark.py <first.app> --against <second.app> --scenario small --runs 4 --navigation-cycles 2 --navigation-route browse-list-scroll`.
