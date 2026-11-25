# Search from Browse Contents

November 25, 2026. Prepared app **0.8.247 /493**.

| Before | After | Why |
| --- | --- | --- |
| The Contents field looked like a folder-wide search. A name inside a chart group could appear to be absent. | The field says “Filter map contents.” Empty results say “No matches on this map.” | The grouped map and the detailed file list describe different sets of names. |
| The route through a chart group cleared any typed text. Users had to find the List mode and re-enter the query to search for an individual small file. | The inside edge of the panel has “Open file list” or “Search file list.” The second action carries the exact query to the same folder. Opening a chart group still opens the unfiltered file list. | Search and deliberate group navigation each retain the expected destination and query. |
| Switching through the existing group action could request the same map again when its cached copy was missing. | A verified map already on screen is retained. The file list reads through the current scan’s existing directory endpoint. | The handoff can go straight to the file-list read and its source and scan checks. |

## Verification

- Mounted comparisons exercised the default and zero-match states at 360 and 370 points in both appearances. The search result kept the vertical viewport and the checked file. The outer Browse frame held across the map-to-list handoff.
- The handoff regression removed the cached map copy while keeping the verified map on screen. It verified the same folder, filter, returned file and cleanup selection, with zero additional tree requests.
- In the live native app, Blocks displayed two small files as one chart group. Searching for `Quarterly notes` showed zero map entries. “Search file list” opened the same folder with the query intact and returned `Quarterly notes.txt`. The separately checked `Reference.iso` stayed selected and was the only cleanup review entry. Discard returned to the same filtered list. The unfiltered action returned four directory entries.
- The live UI linked the production Swift targets and used the exact signed helper from 493. All four file hashes and the saved scan ID matched after the test, with no cleanup receipt. The isolated native integration smoke passed. The prior package’s metadata, desktop binary and helper hashes matched.
- The focused run passed 59 XCTest and 29 Swift Testing cases. The final full suite reported 908 XCTest cases with seven opt-in skips and zero failures. All 283 Swift Testing cases passed.

The file-list action searches the current directory. Supported engines include eligible small files through the live directory endpoint. Older engines show Browse’s existing scanned-list notice.
