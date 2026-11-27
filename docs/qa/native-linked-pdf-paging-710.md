# Keep PDF previews on the same displayed page

Similar PDFs now publishes the two rendered files as one page pair. A page request keeps the previous verified pair and its page number visible. The strip identifies the requested page while loading. The reported page number changes with the images, and a superseded read cannot publish a pair.

The visual catalog validates the exact reference and candidate together before and after rendering. This uses two catalog checks for a pair. Exact file membership, source ownership, page range and the existing cancellation and retirement behavior still apply. A temporary error retains the displayed pair and offers a retry. A changed or retired file clears both previews. Per-file detail zoom continues to use the guarded reader.

## Verification

- A held page-two request leaves the two page-one frames in place. A newer page-three pair publishes first and the late response is discarded. Tests also cover recoverable read failure, non-retryable changed files, and rejection of path swaps, repeated references and mixed page numbers before any catalog request.
- The mounted PDF suite using the signed helper sees **Page 1 of 2** and **Opening page 2** together with both original images. The restored pair displays **Page 2 of 2** without changing either frame. A subsequent catalog recheck retains the selected page, and a mutated candidate is rejected when the two files are requested together. This verifies the mounted state transition. Physical frame pacing remains open.
- All 69 focused tests, three helper-backed visual/catalog integrations and six signed-helper source checks passed. The generated PDF comparison ranked 35 files in 3,012 ms and reported four skips. Strict bundle signature verification passed.
