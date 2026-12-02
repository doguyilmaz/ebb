# Changing the kept copy near the end of a large result

The Groups outline already virtualized its native cells. Build 883 still walked the complete result when a keeper changed, generating an effective keeper path for every match. Finding the selected match and its marker could scan the groups again. With 12,000 two-copy matches, this work ran on the main actor even when just the last group was expanded.

Build 884 records the group position on each outline item. The coordinator resolves the effective keeper when it configures a copy or its comparison marker. It reads the published preference immediately and checks that the path belongs to the current group. An outdated preference falls back to the first copy. Reloading the outline or changing keeper choices clears those cached values. Matched, uniquely identified groups can reuse the filter projection’s position lookup. Older results with repeated IDs retain the outline’s row search. Actions check the current result revision and native row membership before using the position.

## Native window and review

The signed package scanned 4,800 generated files in two directories and verified 2,400 two-copy matches. The native window opened Groups, expanded the last match, and switched the keeper three times. Each time the newly kept row turned off its review checkbox and the other row entered the review. Compare opened the same file pair, with **Originals/Edition 2399.txt** kept and **Delivery/Edition 2399.txt** proposed. The review obtained from the bundled helper contained only the Delivery path, and its keeper list contained only the Originals path. Discarding it returned to the same comparison. Verification covered every byte of the 4,800 files and the digests of the saved scan metadata, scan tree and duplicate result. [Compare window](../../dist/native/Comparisons/883-884/compare.jpg) · [Review window](../../dist/native/Comparisons/883-884/review.jpg)

## Large list measurement

The release XCTest fixture mounts a 960 × 420 AppKit window. It opens the last of 12,000 groups and changes which of its two files stays in place. Each sample includes the keeper action and the coordinator’s update of the mounted outline. After each change the test checks the chosen path, comparison path and native checkbox. The middle row stays unmaterialized. Timings exclude fixture generation, background filtering, pointer travel and physical display presentation.

After warming both release test executables, six paired runs alternated execution order on the same Mac. Each run opened a new window and made twelve keeper changes. Medians were:

| Measurement | 883 | 884 |
| --- | ---: | ---: |
| Mount and initial layout | 36.23 ms | 12.24 ms |
| Keeper change and outline update | 32.35 ms | 0.46 ms |
| Whole test process CPU time | 0.595 s | 0.170 s |
| Whole test process peak resident memory | 91.3 MiB | 89.9 MiB |

Process counters include XCTest startup, fixture preparation and teardown. [All paired samples](../../dist/native/Comparisons/883-884/mounted.json)

## Foreground navigation and remaining latency

On a separate four-photo fixture, a foreground screen capture observed Storage → Duplicates, both image previews, an alternate comparison and the return to Storage. Both packages reached all nine expected states in the measured run after warm-up. On 884, the first changed frame on the two Duplicates entries arrived after 80 and 142 ms. On 883 those observations were 78 and 140 ms. These are single-launch observations taken while a separate build was running. They distinguish the cost of updating the large Groups outline from the remaining page-entry and preview work. They do not establish physical display frame pacing or long-session leak behavior. [Window and process observations](../../dist/native/Comparisons/883-884/navigation.json)

The focused release suite passed 91 tests. Its fixture-dependent integration case also passed separately with the packaged helper, including an independent folder search, PNG and PDF previews, exact-keeper review, Trash and Undo. The signed 2,400-match desktop journey above ended by discarding the review. [Folder integration](../../dist/native/Comparisons/883-884/folder.json) · [File and snapshot checks](../../dist/native/Comparisons/883-884/verified.json)
