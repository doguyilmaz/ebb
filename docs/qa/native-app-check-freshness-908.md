# File checks and removal choices in Apps

Native 0.8.662 (908) records the time the helper finishes a successful app inspection. Reopening the result shows the same time. If an older helper omits the timestamp, the inspector labels the local time “Result received”. Library, Left behind and individual file details use the same rule.

Returning to an app keeps its earlier file list and selection visible while the new check runs. The footer explains what is being checked. The table can accept changes once the result is current and the review is closed. A queued checkbox click must still belong to the same check and contain only eligible paths. Expiry takes effect even if the native expiry timer has not fired yet.

## Verification

- 81 focused native XCTest cases passed. A mounted native outline received a click immediately after review opened, before the next layout, and retained its selection. It accepted input again after closing review. A retained binding from an earlier check could not change the new app selection. Tests also exercised legacy timestamps and expiry.
- The full Go suite and the race suites for the app and server packages passed. The server test checked publication time and repeated reads.
- Both signed packages ran the app inspection smoke journey against disposable local applications. Each completed 19 checks including exact-target removal, protected locations, other installations and Undo. All 18 completed reports per build survived a second read. With 908 each completion time remained identical, including one reread delayed by 365 ms. With 907 the field was absent. [Build 907 results](../../dist/native/Comparisons/907-908/smoke-907.json) and [build 908 results](../../dist/native/Comparisons/907-908/smoke-908.json).
- The native fixtures cover a return during a check and a narrow inspector for a previously removed app. [Rechecking a selection in Library](../../dist/native/Comparisons/907-908/return-to-app-dark.png) and [Left behind at 569 pt](../../dist/native/Comparisons/907-908/left-behind-ready-569-light.png).

## Helper resource comparison

The existing launch-agent benchmark alternated signed helpers over nine measured pairs after a warm-up. Each isolated library contained 97 apps and 128 unrelated LaunchAgent configurations. Every inspection had to identify the same two relevant configurations and preserve the distinction between a verified match and a kept reference.

| Helper measurement | 907 | 908 |
| --- | ---: | ---: |
| Median inspection time | 57.96 ms | 57.99 ms |
| Median inspection CPU time | 123.86 ms | 123.60 ms |
| Median resident memory after inspection | 29.19 MiB | 28.36 MiB |
| Highest recorded lifetime physical footprint | 13.69 MiB | 13.02 MiB |

The median duration differed by 0.03 ms on this fixture. CPU time includes all helper threads. Memory observations describe this run. Foreground frame pacing and long-session leak testing remain separate work. [Per-run counters and helper hashes](../../dist/native/Comparisons/907-908/resources.json).
