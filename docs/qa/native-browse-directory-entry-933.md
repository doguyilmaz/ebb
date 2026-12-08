# Browse sidebar entry · 0.8.687 (933)

Selecting Browse in the sidebar with List selected starts the requested live directory read while AppKit builds the table. The table adopts the read only for the same engine connection, scan, folder spelling, revision, filter and row limit. The existing response checks, error handling and sort preparation still run before publication. Leaving the workspace or invalidating the scan cancels an unclaimed read. A mounted table owns cancellation once it claims the read. Chart modes, saved-only listings, unavailable locations and already loaded queries skip the early request.

## Foreground observation

Five measured fresh launches per package alternated after warm-up on a Mac14,9 with macOS 26.7.1. Each launch opened the same 2,000-entry directory twice from Storage and scrolled it on each visit. ScreenCaptureKit sampled the app window and Vision identified a fixture file name in the captured list. The first-visit name was `Recording 0000.txt` in every trial. [Full observations](../../dist/native/Comparisons/932-933/navigation.json).

| Median | 0.8.686 (932) | 0.8.687 (933) |
| --- | ---: | ---: |
| Sidebar click to first observed workspace content change, first visit | 123.9 ms | 166.3 ms |
| Sidebar click to first visible file name, first visit | 181.8 ms | 166.3 ms |
| Sidebar click to first visible file name, repeat visit | 107.7 ms | 111.4 ms |
| Desktop CPU over both round trips | 697.9 ms | 714.5 ms |
| Sampled desktop physical footprint | 61.0 MiB | 61.8 MiB |

On 932, all five first visits presented an intermediate workspace frame before file names appeared. On 933, all five first changed workspace frames already contained the file name. The first useful frame arrived 15.5 ms earlier in the median, while the first change to the workspace interior arrived 42.4 ms later. The sampler excludes sidebar feedback. Repeat visits, CPU and footprint showed no improvement. The sample covers this sidebar journey with warm filesystem caches. Input delivery and the time to build and draw the window remain open. [Comparison](../../dist/native/Comparisons/932-933/browse.html).

All 40 destination checks passed, all 20 Browse visits yielded visible file names, window bounds stayed fixed, and every repeat visit restored the previous scroll position. Source fingerprints matched and every owned helper exited. The prepared package passed strict deep signature verification.

The final focused run passed 50 native tests covering directory loading, navigation and Browse entry. New checks hold the response before mounting and verify exactly one read, discard a request on a changed destination, cancel on navigation away and skip ineligible sources. To repeat the package measurement, set `EBB_QA_BROWSE_ROW_TIMING=1` and run `scripts/native-launch-benchmark.py <932.app> --against <933.app> --scenario small --runs 5 --navigation-cycles 2 --navigation-route browse-list-scroll`.
