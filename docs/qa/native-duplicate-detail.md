# Progressive duplicate preview detail

November 17, 2026. Sources `2df5171` and `8dd7290`; accepted prepared **0.8.134 /380**. Prepared379 is retained for comparison with its known PDF scaling defect. The seven parent workstreams remain open.

## Behavior and boundaries

Photo/PDF previews initially decode at up to 768 pixels. Actual zoom requests a fresh, guarded decode at up to 2048 pixels; layout and Fit do not read files. The old image stays visible during loading. The higher-resolution bitmap paints into the same logical document, preserving inspection scale and position. A different file/page resets to Fit. PDF page navigation can interrupt detail loading.

The immutable native `CGImage` passes directly to AppKit; the former PNG compression and subsequent decoding are removed. Cache limits are eight entries **and 32 MiB of accounted decoded bitmap storage**, with LRU eviction. This is a cache budget, not a whole-process memory ceiling. Detail replaces the thumbnail; a late thumbnail cannot downgrade it. Re-entering a cached detail/page does not reread it. View teardown releases the image and callback even when SwiftUI retains the native view.

Every detail read retains the existing file-stamp, descriptor, symlink/ancestor, placeholder, input-size and cancellation checks. Changed/unverified identity clears visible and cached previews for that file. Transient errors retain the thumbnail and offer explicit retry. Late/cancelled results cannot publish or enter the cache. Input remains bounded to 32 MiB and raster sources to 100 megapixels. No new removal authority, provider download, original-resolution promise or similar-image matching is introduced.

## Failure found and corrected

Initial 43 focused tests passed, but native live inspection and rendered PDF comparison exposed content shrinking inside an unchanged page rectangle when detail arrived. Bitmap dimensions and viewport assertions alone had missed it. A new content-position assertion reproduced the defect before the production fix, failing at both resolutions for a small PDF page.

The installed CoreGraphics SDK's `CGPDFPage.h` explicitly documents that `CGPDFPageGetDrawingTransform` scales **down**. Its returned transform cannot alone fill a larger detail bitmap. The renderer now maps the rotated page in point space, then explicitly scales to bitmap pixels. Rotated pages also receive the correct output aspect ratio. The tests inspect page content at multiple relative positions, including 0/90/180/270-degree rotations, offset media boxes and both smaller/larger source pages. They compare rendered colors within the same image rather than assuming device color conversion preserves an input gray number exactly. Apple's [PDF transform overview](https://developer.apple.com/library/archive/documentation/GraphicsImaging/Conceptual/drawingwithquartz2d/dq_pdf/dq_pdf.html) describes the page/rotation mapping; the installed SDK header supplied the decisive downscale-only contract.

The first measurement also reported unequal viewport rectangles. Diagnostic values isolated this to capture-time floating-point rounding (maximum 1.54e-12 points), occurring before the detail replacement. After the first render, the detail upgrade preserves the rectangle exactly. This measurement correction is separate from the real PDF content bug; no timer, extra layout retry or production workaround was added for rounding.

## Verification

- **44 focused XCTest functions pass, zero failures/skips:** `Duplicate(Preview|Detail|ImageInspection|Pagination|Comparison)`. Includes actual extra pixels, content geometry, cancellation/coalescing/retry, identity rejection, byte-budget eviction, retained document/zoom/viewport, PDF pagination and image/callback release. Log: `/tmp/ebb-detail-preview-380-final-tests.log`.
- **One additional integration function passes against the exact packaged380 helper:** folder discovery, guarded PNG/PDF previews, exact-keeper review, approval refusal, fixture-only Trash/byte-for-byte Undo and no global scan. Its own helper/fixture are closed/removed by the probe. [Structured result](native-duplicate-detail-integration.json). Total: **45 unique executed functions**; earlier/rerun tests are not counted again.
- CUA operated isolated379/380 copies with four newly generated owned PNG/PDF files. Photo zoom showed additional line detail. Final380 live PDF zoom preserves page-content proportions; scrolling changes only the inspected document. Page 1 → 2 resets that document to Fit while the comparison copy stays on page 1. In-pane expansion and Escape restoration preserve the paired content and keeper choices. Final380 was closed afterward. No real user data was a removal target.
- These are scoped settled-frame checks, not physical trackpad/frame-time acceptance. The existing broad/reference first-frame paint defect remains open; these flows do not resolve it.

## Native component renders and measurements

The same 520×300 AppKit viewport at the same zoom/position, before and after detail arrives:

| Content | Thumbnail | Detail |
| --- | --- | --- |
| Photo | ![Photo thumbnail](native-duplicate-detail-photo-thumbnail.png) | ![Photo detail](native-duplicate-detail-photo-detail.png) |
| PDF | ![PDF thumbnail](native-duplicate-detail-pdf-thumbnail.png) | ![PDF detail](native-duplicate-detail-pdf-detail.png) |

[Rejected379 PDF detail render](native-duplicate-detail-379-pdf-detail.png) records the incorrect content scale. The accepted PDF pair retains matching text/graphic positions with clearer text.

[Raw measurements](native-duplicate-detail-measurements.json) contain all 12 release-mode guarded loads (three per resolution/content), native bitmap bridge timings, and viewport/scale observations. Photo detail reads range from about106 to603 ms, including the outlier; PDF detail reads range32–42 ms on these local generated fixtures. OS cache and concurrent system load were uncontrolled. The diagnostic removed PNG encode/decode roundtrip adds about157 ms for this photo and111 ms for this PDF; those are individual diagnostic samples, **not whole-app speedup figures**. No result was dropped to improve the summary. Native bridge timings exclude decode/draw work. This does not establish cold-start, frame pacing, broad media performance or leak freedom.

The fixture generator and release measurement source remain under `/private/tmp/ebb-detail-preview-379-v5zaflv_` as `DetailFixtures.swift` and `DetailMeasurement.swift`. The generated media and isolated comparison apps remain available. Build products are disposable; tests and the evidence above are the durable acceptance record.

## Preservation and cleanup

[Structured evidence](native-duplicate-detail.json) records package hashes, live scope and cleanup. All **105 prior comparison apps /525 recorded file hashes** remain unchanged, as do all four new media fixtures (18,430,346 bytes). Prepared379 and380 pass strict deep signature verification. Normal installed targets were not replaced. Both prepared versions and isolated QA copies remain available.

After build/test/measurement/app/helper owners exited, three exact owned build/cache directories and two temporary executables passed ownership, directory identity and no-open-file checks. Removed allocation: **13,202 files /1,525,534,720 bytes**. All five exact paths are absent; final380 package hashes/signature still match. This is allocated artifact size, not net APFS free-space growth. No worktrees or user files were removed.

## Remaining work

Similar-image discovery, richer results, broad/reference painting, physical trackpad/frame pacing, full design acceptance, whole-app memory profiling and the other parent workstreams remain open in [NATIVE-REMAINING.md](../NATIVE-REMAINING.md).
