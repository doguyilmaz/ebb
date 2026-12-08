# Retry a PDF page without closing the comparison

Build **0.8.231 /477** keeps the last opened page, its zoom and the current page number when a different page of the same PDF is temporarily unreadable. The affected preview names the unavailable page and offers Retry. The neighboring file and pagination remain in place. An unavailable first preview can also be retried in its own well.

The retry requests the same path, stamp and page through the guarded reader. A changed or unverified file retires its displayed bitmap and cached pages. Its message asks for a new search and offers no retry under the old identity. Similar images and PDFs also withhold retry for a retired identity. No preview operation can select a keeper or start cleanup.

The narrow details shown before a preview now size the date and recoverable amount by their text widths. At 190 points both fit with at least a six-point gap. The kept copy uses the full date line. [Before](images/duplicates477-caption-before.png), [after](images/duplicates477-caption-after.png).

## Verification

- A new XCTest failed on build 476's source when the pending PDF read blanked the open page. The fixed source retains the image and its inspection identity, sends the exact failed page on Retry and installs the new image only on success. Other tests cover initial-read retry, cache invalidation on changed files and the narrow caption.
- Two 11-step native PDF replays passed in 5.7 and 5.5 seconds. The isolated desktop used this build's Swift code and the previous signed helper to seed and open two identical, authored PDFs. After opening page 2, the live check removed read permission from the kept fixture file. Page 2 remained visible and Retry named page 3. Restoring permissions changed the file stamp. Retry cleared the old preview and requested a new search. With the search set to 1 MB, a current result opened page 3. Both original SHA-256 hashes matched, permissions were restored and no cleanup plan was produced. [Live retry](images/duplicates477-retry-page.png).
- The full Swift run reported 884 XCTest cases with seven skips and zero failures, plus 277 passing Swift Testing cases. The helper packaged in build 477 separately passed the guarded Similar images and Similar PDFs integrations. The PDF fixture ranked 35 candidates, skipped four and reported 8,171 ms under this test's workload.
- Builds 476 and 477 passed strict signature verification. The build 476 plist, executable and helper matched their hashes from before this work.

## Broad and reference drawing

The nonshipping comparison fixture now records its actual AppKit window flags at each toggle and the next eight display-link callbacks. The unchanged comparison UI was exercised twice through a recorded broad → reference → broad route after the first walkthrough. The fixture was then relinked against 477 and the route passed again. The six baseline transitions and two candidate transitions all had a key, marked-visible and unoccluded window, while `NSApp.isActive` remained false. The first callback arrived 34.8–49.7 ms after the baseline actions and 38.2–46.6 ms after the candidate actions.

A baseline capture after returning to broad results still omitted trailing row controls even after the layout had settled. The candidate capture was complete on that pass. Argent declined video recording on macOS. These app-window captures and callback timestamps do not establish the first pixel presented on a foreground display. Further foreground reproduction and physical timing remain open. The caption spacing change addresses observed text truncation independently of the intermittent missing drawing.

The live recovery also exposed a separate source-of-options question. The fixture result had been saved with the CLI at 1 MiB. Its fresh desktop preferred 10 MB and showed “New options apply on search”. Search again initially applied 10 MB and returned no matches. Choosing the smallest preset and searching again verified the current files and completed page recovery. Build 478 provides a separate repeat action for the saved options. [Follow-up and live results](native-duplicate-search-options.md).
