# Compare scans with known coverage gaps

Build **0.8.448 /694** shows the current scan's read issues and observed online-only counts in the expanded Storage details header. The comparison identifies whether the current scan, previous scan or both had known gaps. Its footer stays outside the scrollable rows. History identifies the From or To scan and uses recorded differences as its count when either side had gaps. Empty results use the same qualification.

The warning follows the active pair. History can show it from saved scan metadata while the comparison is loading. Storage accepts a comparison for the active snapshot and its recorded source. The engine still supplies the actual measured size deltas and the user can inspect them in either screen.

## Verification

The signed package ran two bound scans in an isolated profile on an owned APFS folder. Between scans only the permission of a populated directory changed. The second scan had one read issue and recorded a decrease of 12,582,912 bytes. In the live app, Storage details showed the current-scan warning and the recorded folder delta. Open History led to the same row and a To-scan warning. Swap scans reversed the displayed delta and moved the warning to From. Operation history was empty and all three fixture file hashes matched after restoring access.

The hosted AppKit tests check light and dark at the minimum Storage workspace size, with both read issues and an online-only folder. The top 150 points of the Storage workspace are pixel-identical before and after loading. The tests verify that a 40-row comparison scrolls separately from its note and that History keeps the same native table frame while a comparison loads or reverses direction.

All 15 focused XCTest cases, nine Swift Testing cases, Go history and scan-coverage tests, strict package signature verification and five packaged bound-scan smoke checks passed. Both appearance renders were inspected and retained in the local comparison catalog.

The proof covers known scan coverage. Older history entries without coverage observations and live cloud-provider transitions remain separate verification gaps.
