# Large Files result ownership

Prepared **0.8.168 /414** from `515c6d6` and `86338b4`.

Two mounted Browse tests reproduced the problem on 413. Large Files already had rows while the first chart response was held, yet the table rejected input. After a move to Archive, a 503 from the file endpoint left the previous folder’s rows visible and enabled. Pressing Space added a previous-folder file to cleanup.

Browse now admits a Large Files result only for the current folder, scan, revision, connection, minimum size and age. It checks the returned folder path before publishing. A ready result can receive input during the initial chart read. A folder transition disables the previous table until the folder is confirmed. A failed file read keeps the panel and column headers in place and offers a local retry. Parent navigation remains available for a folder already confirmed by the chart even if its file read fails.

The mounted test sends Space in the failed state and checks that the cleanup selection stays empty. Reissuing the same owned query restores input, and Space then selects the expected Archive file. The table identity and panel edges remain stable. The test checks that Retry is drawn and exercises recovery at the query layer. State tests cover cancelled reads, cached-query reuse, a delayed response retired by scan invalidation and an unexpected response path. The existing List, map and filter appearance tests remain in the suite.

The packaged helper passed five authenticated queries across two owned folders, including size and age changes and an empty result. It returned the requested folder in each response. A request without its token returned 401, and the three fixture file hashes matched after the scan and queries. The Go file and route-authorization tests passed. The app passed strict signature verification, and 700 recorded file hashes across 140 earlier bundles matched.

The final Swift run passed **1,042 tests** with seven optional skips. The native interaction evidence comes from mounted AppKit and SwiftUI views. Removing the idle, ownership-checked build, render and fixture directory released 1,381,089,280 allocated bytes.
