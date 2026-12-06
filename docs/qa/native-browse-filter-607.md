# Browse file filter preserves the original viewport

Build **0.8.361 /607** keeps the unfiltered and active-search scroll positions separate. Clearing the search returns to the original list position. Reopening a table while the same search is active restores that search’s own viewport. A new search starts from the first result. The folder, native table and cleanup draft stay in place during an in-folder search.

| Mounted 100-file fixture | Before filtering | After clearing in 606 | After clearing in 607 |
| --- | ---: | ---: | ---: |
| Live List, dark, 1,200 × 740 pt | 3,468 pt | 0 pt | 3,468 pt |
| Recorded List, light, 1,380 × 900 pt | 3,308 pt | 0 pt | 3,308 pt |
| Large files, light, 1,380 × 900 pt | 3,356 pt | 0 pt | 3,356 pt |

These are AppKit clip-view offsets from the top of the document. The fixture includes a long filename with Vietnamese and CJK characters, a query with one hit and a query with no hits. While the live directory response is held, the earlier table remains visible at the earlier offset and its commands are disabled. When the new rows arrive, the table and scrollbar keep the same exterior bounds. The cleanup draft still contains the file checked at the start.

The scroll container now lays out the new document before constraining the saved offset. The first implementation kept the saved offset correctly in memory but constrained it against the former one-row document. AppKit clamped the offset to zero before growing the table. A second check remounts a table with the active search and verifies the distinct filtered and unfiltered offsets, including a filter with the same result membership.

The prepared app passes strict deep signature verification and the bound-directory smoke passed with its exact helper. The build 606 desktop executable, helper and Info.plist retained their hashes. An isolated dark Browse fixture linked the same Swift development sources with the identical prepared helper. Argent opened the saved list and scrolled to **Delivery frame 039.mov**. In the locked macOS session, the fallback tree could locate the search field but the recorded input did not reach it. Foreground search and clearing remain open for an unlocked session. All 120 fixture files and the saved scan metadata and tree retained their hashes and modification times. The QA app and helper stopped independently of the normal ebb instance.

XCTest ran 1,032 tests with zero failures and seven skips for optional fixtures or visible popover presentation. All 321 Swift Testing cases passed serially. Two scan event storm tests timed out during the connection step in the first full run. They passed both on their own and in the serial run. The timeout under full concurrency remains unclassified.
