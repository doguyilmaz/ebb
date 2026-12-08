# Find the changed pages in a PDF comparison

Similar PDFs now keeps the visual difference already computed for each pair of corresponding pages. The comparison shows a page strip with one button per page. Taller bars show where the current pair differs most. A page with no measured difference is still available to inspect. Page buttons open the same page in both panes, and the existing arrows and largest-change shortcut remain available.

The strip fits in the same place while moving through candidates, including when no candidate is visible after filtering. The earlier strip remains visible but paging is paused during an owned recheck until the displayed source is verified. The strip represents the rendered visual comparison at the analyzer’s resolution. Exact-copy review still depends on its separate content verification and explicit selection.

## Verification

- The 12-page fixture fits the first, middle and last buttons in a narrow comparison in both appearances. Candidate steps preserve the page counter and strip position. The typed score sequence rejects invalid values and retains the first peak when several pages tie.
- The signed helper’s PDF fixture compared 35 candidates in 3,109 ms and recorded four skips. Visually unchanged pages had zero measured distance even with different file bytes. A one-page edit appeared on page two, and a page-order change appeared on both pages. The mounted workspace verified both previews loading page two with their frames unchanged, a retained page after recheck, rejection of stale or out-of-range previews and unchanged source files.
- The 66 focused cases and all three helper-backed visual and catalog integrations passed. Strict prepared-bundle verification and six bound-source checks passed. The captured comparison uses genuine generated PDFs in a mounted native workspace. Foreground input and physical frame pacing remain open.
