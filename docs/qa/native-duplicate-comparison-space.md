# Duplicate comparison space and live PDF verification

Candidate **0.8.80 /326**, source `fdfdd9aae8db4769f5bb8de31b703f22703cb961`, remains a comparison checkpoint rather than the final accepted product design.

## Change

The two preview captions now use matching two-row layouts: filename and location on the left, allocated size and modification date on the right. Long names and locations truncate in the middle and retain their full-path help; the native copies list retains its location rows. The recovered 44 points go to the previews at the supported minimum window size without shrinking the existing copies viewport. Larger windows can use up to 320 points of preview height, and in-pane enlargement remains available.

Search progress occupies the existing result-status row. The action region stays 140 points wide instead of reserving 290 points for both progress and a button. Starting, comparing and stopping retain the same native panes and frames. No content-reading, matching, removal or preview-cache authority changed.

## Verification

- `swift test --filter Duplicate`: 60 XCTest and 3 Swift Testing functions passed, zero failures. Existing checks cover paired headings, complete visible copy rows, supported window sizes/appearances, result-mode transitions, progress-frame stability, preview/page/cache ownership and verified review requests. Log: `/tmp/ebb-comparison-326-tests.log`.
- Release packaging and strict deep ad-hoc signature verification passed. The isolated QA copy used the candidate helper with its existing isolated home/port/environment. The installed service and ordinary app were not changed.
- Live QA opened the general workspace with all right-hand controls visible, loaded both 640 × 360 PNG previews and refreshed the owned sample scan/search (356 scanned files, four matching groups). The immediate observed refreshed result was complete.
- Live multi-page PDF QA loaded both three-page fixtures, directly selected page 3 on the kept file while the other remained on page 1, refused page 99 without changing the displayed PDF page, and accepted correction to page 2. In-pane enlargement showed the actual page 3/page 2 artwork; Escape restored the copies list. Changing the keeper preserved each file's page (now 2/3), and Groups → Compare restored both cached pages and keeper choice.
- Reviewing that match showed exactly `Archive report copy.pdf`, with the other PDF kept. The review was discarded. No Trash action was executed. The QA app and helper were closed afterward.
- Twelve earlier app packages passed preservation checks, including the normal277 bundle and previous325; all eight baseline fixture files remained byte-identical. Approximately 115 MB of identity-verified, finished release/render intermediates were removed; reusable debug inputs and all comparison packages remain.

## Evidence and limitations

[Machine-readable preservation and package evidence](native-duplicate-comparison-space.json). Mounted reference-mode renders: [minimum light](images/comparison326-reference-1112-light.png), [wide dark](images/comparison326-reference-1292-dark.png). These are controlled fixture renders, not live screenshots; zero allocated bytes and capability-disabled review in those fixtures do not describe the live package.

The mounted general-result capture still omitted some right-hand paint even though geometry checks passed. The live initial and refreshed general results were complete in this replay. This does **not** establish a root cause, worst-case transition duration or physical frame rate, nor close the earlier immediate reverse-transition paint observation. Continue first-frame/motion profiling rather than equating test passes with smoothness.

This closes the previously pending live multi-page PDF journey. Overall premium composition/branding, reference feature parity, similarity/arbitrary-location duplicates, optional cloud/external-source safety and measured whole-app performance/leaks remain open under the full goal.
