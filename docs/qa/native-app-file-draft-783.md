# Change one app-file choice while reading its evidence

Build **0.8.537 /783** adds the current selection status to the existing file evidence pane and puts its action next to Copy location. The exact file can be included or removed from the draft while its relationship, full path and removal effect remain visible. Returning to App files retains the native outline and the other choices.

Current, eligible files show the action. Kept files and earlier results continue to show their evidence. The draft action checks the active application, current connection and inventory object before changing a path. Live and earlier-installation queries also require an unexpired inspection. A replaced inventory cannot authorize an earlier row, even at the same path. The file choice does not open or execute a review.

The focused run passed 82 XCTest cases. The mounted 610-point fixture checks a long container-identity string, both selection labels, the same scroll viewport when the result becomes read-only and the original outline after replacement. The three evidence tests passed again after extending the mounted fixture to light and dark. A separate regression tries an exact current file, a group, a protected file and a replaced-result node. The current file changes just its own entry.

## Live Library and packaged helper

Two foreground launches per ad-hoc signed build used the same owned fixture. In build 782 the preference file showed **Available for review**. In 783 each launch removed it from the draft, included it again, then removed it and returned to App files. The actual removal review showed one bundle moving to Trash, with the preference file listed outside the review. Each review was discarded before approval. The window bounds and fixture fingerprints were unchanged, and the owned helper exited after quit.

The packaged-helper checks also passed the installed-app and Left behind flows using disposable files, including byte-exact Undo. The foreground comparison covers Library. The saved-library and Left behind evidence controls were checked through the shared mounted pane and model; those two routes and spoken VoiceOver still need a separate live pass. This run did not measure the feature's CPU, memory or frame pacing.

[Before and after](../../dist/native/Comparisons/782-783/file-evidence.html) · [Live observations](../../dist/native/Comparisons/782-783/live.json) · [Installed-app helper](../../dist/native/Comparisons/782-783/app-helper.json) · [Left behind helper](../../dist/native/Comparisons/782-783/absent-helper.json)

## Repeated exact-copy image previews

On Mac14,9 and macOS 26.7.1, three measured pairs followed one warm-up per build. Each launch opened three image previews and revisited Duplicates from Storage three times on the same 28-file saved fixture. The original probe stopped when a system notification overlapped the test window. The replay placed the owned window left of the notification stack and kept the foreground and overlap checks enabled. All 120 actions, including warm-ups, verified their targets and preserved endpoint window bounds. The saved data and fixture fingerprints were unchanged and the helper exited every time.

| Median | 782 | 783 |
| --- | ---: | ---: |
| Desktop CPU for the 15-action route | 2,125 ms | 2,163 ms |
| Desktop lifetime peak physical footprint | 74.2 MiB | 73.1 MiB |
| Helper CPU during the route | 2.40 ms | 2.96 ms |
| Helper lifetime peak physical footprint | 8.20 MiB | 8.36 MiB |
| Desktop physical footprint during three seconds of post-route idle | 70.9 MiB | 69.8 MiB |
| First visible window | 303 ms | 358 ms |

The desktop CPU and footprint ranges overlap. All three first-window readings for 783 were later in this series, with ranges of 295–331 ms and 354–366 ms. These are fresh processes with warm OS caches and synthetic Accessibility input. The captured window frames do not establish display refresh pacing. Four cycles and three seconds of idle are too short to establish long-run retention or absence of leaks.

[Raw CPU, footprint, I/O and capture observations](../../dist/native/Comparisons/782-783/duplicate-repeat.json)

## Packaged scan and reviewed file operations

Three alternating measured pairs after warm-up scanned the same 55,032 files and 55,279 directories, including 16 duplicate groups. Every saved tree fingerprint matched. Each replay checks the reviewed paths and surviving copies, moves only the selected generated files to Trash, and compares their bytes after separate Undo operations.

| Median | 782 | 783 |
| --- | ---: | ---: |
| Full scan wall time | 992 ms | 949 ms |
| Full scan helper CPU | 3.74 s | 3.66 s |
| Full scan peak physical footprint | 24.2 MiB | 24.4 MiB |
| Exact-copy discovery | 22.3 ms | 25.0 ms |
| Review preparation | 2.8 ms | 3.1 ms |
| Trash selected copies | 41.2 ms | 48.0 ms |

Scan wall times span 956–1,072 ms and 922–988 ms, respectively. This is a local folder-heavy workload with warm metadata caches and a fresh process for each scan. Provider, real volume disconnect and cold-cache performance remain open.

[Raw scan, CPU, footprint and exact-operation observations](../../dist/native/Comparisons/782-783/scan-and-operations.json)

## Independent launch timing

Three measured pairs on each of the empty and 28-file saved fixtures launched the staged binaries directly without Accessibility or window polling. The empty workspace mounted in a median 321 ms on 782 and 320 ms on 783. The saved workspace mounted in a median 356 ms and 402 ms, respectively, with overlapping ranges of 323–358 ms and 319–446 ms. The saved-workspace mount phase after connection was nearly unchanged at 55.9 and 56.2 ms. The longest helper connection phase was 44 ms on 782 and 114 ms on 783. In the empty warm-up, 783 spent 572 ms before Swift entry. The three measured entry times after warm-up were 9–15 ms. Visible first-window timing and attribution on a distribution-signed package remain open.

[Raw in-process launch phases](../../dist/native/Comparisons/782-783/launch-repeat.json)
