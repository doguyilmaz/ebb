# Keeping the selected Browse file through cleanup

Build 0.8.669 (915) keeps the UTF-8 spelling of each scanned path when checking files, restoring the table highlight after a sort, listing checked files outside a filter, preparing a review and processing a partial receipt. The map uses the same selection as the table. Its pointer, keyboard and accessibility targets distinguish two entries even if the paths look alike and the underlying node identifiers match.

## What changed for the person reviewing files

The 914 selection used Swift string equality. The composed and decomposed spellings of `café.pdf` produced a set with one entry, and checking or protecting either spelling matched the other. Build 915 can include both files, remove only the one picked and preserve an unchecked or unprocessed sibling. The helper still receives ordinary strings with their original bytes. The protocol and saved scan format are unchanged.

The mounted workspace selected the second PDF with Space, reversed the size sort, and checked the exact row and hidden-selection state. A two-file review carried both spellings and the original scan identifier through the transport. Removing one using the context menu produced a one-file request containing exactly the other spelling. Mixed cloud protection excluded only its own row. A partial receipt with one completed file left the other file and its finding selected. In Rings, Blocks and Columns, the two fixture entries shared a node ID and received independent layers, context menu additions and removals.

116 XCTest cases and 63 Swift Testing cases passed in the focused run, including the native table callback and chart teardown checks. The strengthened protection and partial receipt cases were each rerun after the broad run and passed.

## Real file operations

The packaged helper scanned a temporary APFS folder inside an isolated ebb home. Two real PDFs used different spellings in different parent folders. Each directory listing and the joint plan contained the recorded path bytes. Each file was then reviewed alone, moved to the sandbox Trash and restored. Both receipts matched the selected path. Filename bytes, inode, modification time and SHA-256 matched after Undo, and the other file's identity, time and contents stayed intact. The same-directory pair was tested with native scan records. Mounting an additional ExFAT image was unavailable on this host, so actual same-directory provider behavior remains unverified. [Operation record](../../dist/native/Comparisons/914-915/roundtrip.json).

## Resource measurements

On a Mac14,9 running macOS 26.7.1, build 915 opened a 2,000-entry directory in two fresh app/helper sessions after a warm-up. Each measured session made ten Storage → Browse → Storage round trips. All 40 destinations were reached. All 20 wheel inputs moved the list, all 18 later returns restored its prior position, the window bounds stayed fixed, the fixture fingerprints matched and the helpers exited.

| Desktop measure | Observed |
| --- | ---: |
| CPU time across ten round trips, median | 3.04 s over 19.20 s elapsed |
| Physical footprint at the end of each round trip, range | 59.24–60.25 MiB |
| CPU time in three seconds idle before navigation, median | 2.10 ms |
| CPU time in three seconds idle after navigation, median | 82.44 ms |
| Physical footprint during the idle sample after navigation, median | 68.20 MiB |
| First Browse entry to last observed content change, two sessions | 188.4 ms and 194.8 ms |

The three-second idle observation and two short navigation sessions do not establish persistent memory growth or leak freedom. Post-navigation CPU and memory settling, first-entry rendering, and distinguishable labels for visually identical paths at confirmation remain open. [Raw navigation and resource samples](../../dist/native/Comparisons/914-915/resources.json) · [Footprint by round trip](../../dist/native/Comparisons/914-915/footprint.html).
