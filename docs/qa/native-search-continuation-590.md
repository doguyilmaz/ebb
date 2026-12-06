# Continuing a Spotlight search

Build **0.8.344 / 590** keeps the query, search scope and highlighted result in the current app session. Reopening **Search ebb** selects the query text, so typing starts a new query while the arrow keys and Return can continue the earlier one. A highlighted result away from the top is brought into view when the native table lays out.

Completed file results are reused when the service, saved scan, scope and query still match. A new scan or service connection retires the associated rows and file selection even when the panel is closed. Search keeps the query and scope and searches the new source on reopening. The existing location and size labels continue to distinguish same-named files, and file actions still require their saved scan to own the destination.

The query and selection live in the workspace and are cleared when its session stops.

## Verification

- The signed desktop app searched a bound local scan for **Harbor Report** in **Files**. The two results showed different containing folders and sizes. Down and Return opened the 2025 report at its exact path in Browse. After closing the detail, Command-K restored the query, scope and the highlighted 2025 result.
- A new scan of the same folder completed while Search was closed. Reopening Search kept the text and scope, and the refreshed list highlighted its first result. A single typed `s` replaced the retained query. Completing it as **source Notes** returned the third fixture file.
- The fixture kept all three file hashes and ended with zero pending reviews and operations. The packaged helper passed the bound-scan, replacement refusal and explicit recovery checks. The 589 and 590 signatures verified.
- The 36 focused XCTest cases include a recreated native palette, a restored selection below the visible area, reuse of one completed file search without a second service request, retirement of a held response when the scan changes, and a fresh read after reconnecting.

The first full XCTest run stopped after a background request tried to use an invalidated test session. The second finished 1,013 cases with seven skips and one failure. The Connections layout test sometimes measured the loading message because it contains the heading “Available disks.” The corrected test measures the whole heading and waits for the independent disk read. A final targeted run passed 36 XCTest cases and all three scan-event cases that had timed out during the second full run. The first full Swift Testing run passed all 317 cases.

The live walkthrough uses a local folder. Below-fold restoration is covered by a mounted AppKit test. Spoken VoiceOver traversal and physical frame timing remain open.
