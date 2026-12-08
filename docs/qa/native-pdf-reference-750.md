# Keep the PDF reference visible during candidate changes

Build **0.8.504 /750** keeps the reference on screen when the comparison changes to another file on the same page. The left AppKit preview keeps the verified image and its viewport. **Opening comparison…** identifies the pending replacement. The right side shows the new filename and waits for its verified preview. Turning pages in the same pair still presents both newly verified pages together.

The column for rank numbers is sized for the current results list. In the 35-result fixture it uses 24 points where the previous list used 52. A complete **Archive Edition.PDF** fits in the compact rail. A 20,000-result list still has room for five-digit ranks, and selection does not change the spacing.

## Compare 749 and 750

Open Similar PDFs, select page two, then switch to a different candidate. The before and after captures use the same 900 × 704 point mounted workspace and generated PDF files. The earlier source unmounted both previews during the switch. In 750 the reference stays visible during the request and is the same native view and image after completion. [Open the paired captures](../../dist/native/Comparisons/749-750/pdf.html).

## Verification

The baseline replay observed zero native preview views immediately after the candidate changed. The replacement check expects one unchanged native reference while the candidate loads, and the identical reference view and image when the second page frame appears. Losing verification on a changed file clears the retained reference.

The layout tests now measure the glyph ink in all twelve page-number cells. OCR sometimes combines adjacent digits or omits a digit visible in the frame. The recheck test compares the exact page-counter pixels and validates the selected page in the active result.

The 43 focused XCTest cases passed. The full run completed 1,174 XCTest cases with seven optional skips and zero failures, plus 356 Swift Testing cases. The earlier Browse name and PDF digit assertions both passed in the complete run. The packaged PDF replay initially missed the pending-page caption when Vision read the full window. The captured frame shows page one still displayed and **Opening page 2…** in the strip. The replay now reads the strip region and separately checks both retained frame identities. [Pending-page capture](../../dist/native/Comparisons/749-750/750-pending-page.png).

The prepared 750 app passed strict local signature verification. Its bundled helper passed the native image and PDF replays and six bound-location checks. The PDF replay preserved all source PDFs until its intentional changed-file refusal fixture. [Packaged checks](../../dist/native/Comparisons/749-750/packaged-checks.json).

The helper still revalidates both files before and after reading the pair. This checkpoint measures retained UI frames and measured text width. It leaves PDF decoding throughput, full-app energy and physical frame timing for the release performance matrix.
