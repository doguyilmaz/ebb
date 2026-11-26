# Keep the PDF comparison in place after a recheck

Build **0.8.350 /596** preserves the native candidate table and the row at the top of its viewport when a new result arrives for the same folder and reference path. If the former top result disappears, the list reveals the current candidate. The same list behavior applies to Similar images.

| Before | After |
| --- | --- |
| Similar PDFs rebuilt its comparison and native candidate list when a recheck completed. The mounted 80-candidate fixture moved from 1,601 to 1,738 points of vertical scroll. | The same table and viewport retain the reading position and selected candidate through a recheck. |
| Each new PDF result returned the pager to page one. The visible previous result still offered page actions while its catalog was being replaced. | A newly verified result for the same stamped document keeps the open page. Page actions become available when its catalog is ready. A different document or page count starts at page one. |

The preview cards still use the new result identity. A preserved page is read from the new catalog under its current file checks.

## Verification

- The mounted 80-candidate recheck retained the same AppKit table and viewport, its selected candidate, and the 1,601-point offset. Page 7 remained visible through the held recheck and the first layout after completion. A replacement reference at the same path with two pages opened at page one. Navigation requests for a retired result or an out-of-range page did not change the selection.
- 70 targeted XCTest cases passed. Three opt-in cases passed separately against the packaged 596 helper, covering the native visual catalog and both mounted comparison workspaces. The PDF case reran a real 35-candidate comparison, kept its selected PDF and page two, and read that page from the renewed catalog. Changed files and retired results still failed preview validation.
- The complete Swift Testing run passed 317 cases in 64 suites. Strict recursive signature verification and the bound scan smoke test passed. Build 595’s executable, bundled helper and Info.plist matched their recorded hashes. The AppKit checks cover viewport identity and geometry. Foreground frame pacing was outside this run.
