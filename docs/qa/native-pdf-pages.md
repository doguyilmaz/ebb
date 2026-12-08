# Native multi-page PDF comparison

Prepared candidate **0.8.69 / 315**, main source `0dceb47`, final page-input refinement `4fc79be`. [Structured verification](native-pdf-pages.json). This extends the [duplicate-comparison checkpoint](native-duplicate-comparison.md); it does not complete the broad redesign or similarity/scoped-search work.

## Behavior

Each loaded PDF preview now has Previous/Next and a native page-number field. Press Return to jump to any valid page; each comparison pane navigates independently. Image and one-page PDF previews retain their existing caption. Page controls occupy the same preview well, so opening later pages does not add an outer row or move the copies list. Accessibility labels identify the kept versus comparison pane.

During an uncached page load, the current image and displayed page number remain in place with a small progress indicator. The page number commits on success; invalid input stays editable with an inline indication and a short range hint. Failed reads show the existing safe-read error instead of presenting a newly requested page as loaded. Leaving the pane cancels ownership; a retired task cannot publish pixels or insert into the cache.

Requests and cache keys include the page number as well as path, exact engine result and file stamp. The existing eight-image LRU is shared across pages and files, with no unbounded document/page cache. Recreated cards restore the most recently opened page still present in that bounded cache, including after keeper/view changes. No file read is triggered by the cache itself.

## Reading and removal boundaries

The loader renders the requested page through CoreGraphics outside the UI actor. It rejects nonpositive/out-of-range PDF pages and non-first image pages. All uncached page reads retain the existing 32 MiB input limit, 768-pixel maximum output, no-follow descriptor chain, resident/regular-file requirements, engine device/inode/size/nanosecond metadata binding and post-read validation. No document data or CGPDFDocument is retained between requests; only the bounded raster cache survives. A changed file is rejected when another page is requested.

These are result-bound preview snapshots, not evidence that the file is still unchanged after a cached image was opened. Previewing a page does not change keeper choices, engine duplicate verification, selection grants or removal authority. The Go scanner/API were not changed. PDF semantic similarity, arbitrary nonidentical document pairing and arbitrary unscanned-location support remain separate open work. Native decoder CPU/memory under adversarial documents and whole-app physical performance are not certified by these tests.

## Verification

- Final broad suite at `0dceb47`: **543 XCTest + 235 Swift Testing = 778 successful functions**, two optional XCTest skips, no failures. The skipped signed-universal fixture and owned-helper absent-store gate are not counted as passed. Log: `/tmp/ebb-pdf-321-full-final.log`.
- Final focused suite after the page-number input refinement at `4fc79be`: **47 XCTest + 3 Swift Testing = 50 successful functions**, no failures. Log: `/tmp/ebb-pdf-321-input-final.log`.
- Native authored two-page PDF testing verifies different rendered page bytes, exact page count, invalid/beyond-end page rejection, bounded dimensions, unchanged fixture bytes and rejection of a replaced file on a later-page request. Image page two is rejected before the read callback.
- State/cache tests verify separate page keys, warm restoration without reading, shared LRU eviction, new-result/changed-stamp isolation, retention of the old image while waiting, page-number commit on success, rejected navigation bounds and cancellation. The cancellation test awaits the actual retired task before checking that no late page/cache update occurred; it does not rely on sleeps.
- Six loaded-preview variants cover light/dark and 100/220/480-point wells at a 320-point panel width. Existing paired-workspace, copy-selection, keeper, engine-stamp and verified-removal tests also pass.

An earlier broad run failed the rendered-text test: whole-image Vision segmentation omitted a filename that was visibly present below the authored document illustration. The failed render was inspected; no application overflow was found. The verifier now recognizes the actual controls/file-info region, preserving the same required labels and page-before-filename geometry assertions. The failed run is not counted as passing, and no product-layout fix is claimed for that OCR false positive.

The retained images below are mounted native components with an authored bitmap document illustration. Native PDF rendering is separately exercised by the runtime tests; these are not live application screenshots.

![Compact PDF controls](images/pdf321-pdf-pages-100-light.png)
![Larger PDF controls](images/pdf321-pdf-pages-220-light.png)
![Enlarged dark PDF controls](images/pdf321-pdf-pages-480-dark.png)

Release packaging and strict/deep signatures passed for candidate315 and the closed isolated QA copy. Candidate315, previous314 and normal277 fingerprints were preserved; 15 authored fixture files retained their identities and hashes. No file removal or service action ran. Identity-checked owned release/render intermediates totaling 110,845,952 allocated bytes were removed; comparison apps, reusable debug/SDK caches and authored live-QA PDFs remain.

## Live follow-up

CUA still returned **`Computer Use server error -10005: cgWindowNotFound`** for already-running Finder before any QA application launch. Live page typing, keyboard behavior, pane enlargement and page retention through keeper/Groups changes remain **unverified in the packaged app**. Do not substitute the mounted tests for those checks.

Two byte-identical authored three-page PDFs are retained in the private SampleDisk folder `Duplicate pages QA 321-kjbkzskn`, each 1,202,006 bytes. CoreGraphics independently verified the three page handles and 500 × 650 page boxes; this is fixture validation, not live app interaction. Once window access returns, scan that isolated scope, load both PDFs, navigate to pages two/three, type valid/invalid page numbers, enlarge/Escape, swap the keeper, switch Groups/Compare and verify page/cache retention plus new-result invalidation. Also complete the preceding Apps → Helpers live-QA gap on the same candidate. Execute no removal or service-control action for these checks.
