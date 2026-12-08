# Native duplicate preview inspection

November 17, 2026. Source `6c238a7`, prepared **0.8.130 /376**. Scoped live acceptance passed; broader duplicate and performance work remains open.

## Behavior

The paired image/PDF previews now contain an AppKit viewport with zoom out, fit and zoom in controls. Pinch, double-click, drag and `+` / `−` / `0` are handled within the preview. The surrounding comparison card keeps its size. Fit centers each axis independently and does not enlarge small source previews. Zoom is bounded; panning cannot leave the image behind. Resizing a fitted preview refits it; resizing an inspected preview preserves its center where the image bounds permit it.

Repeated updates with the same decoded image preserve the inspected position. A different image or completed PDF page resets to fit. The viewport receives only an already decoded `NSImage`: it adds no file access, changes no keeper/removal authority and retains the existing guarded loader, file-stamp validation, cancellation and eight-entry cache. Preview decoding remains bounded to 768 pixels. Zoom is inspection of that loaded preview, **not full-resolution original rendering**; the native hint states this and points to Show in Finder for the original.

## Automated evidence

- The first run caught two genuine interaction bugs: direct clip scrolling escaped the image bounds, and viewport resizing captured the center after AppKit had changed it. The fixes constrain explicit scroll requests and capture the center before resizing. Assertions were retained.
- Live inspection then found a third bug: the first keyboard test invoked `keyDown` directly, missing failed native focus transfer. The strengthened test clicks the document and routes the key through the window's actual first responder; it reproduced the failure. The image document now accepts focus and forwards inspection keys to its viewport. Modified application shortcuts continue through the responder chain. All eight tests pass after this correction.
- All eight `DuplicateImageInspectionTests` pass: fit/centering, bounded zoom/pan, unchanged card/control geometry, same-image continuity, different-image reset, resize behavior, keyboard operation and release of the viewport/decoded image after teardown.
- `swift test --filter Duplicate`: 99 XCTest functions, one helper-dependent integration function explicitly skipped, zero failures; three additional Swift Testing functions pass. Thus 101 executed functions pass. This includes guarded PNG/PDF loading, preview cache, keeper identity, pagination, comparison layouts, refresh continuity and stale connection results.
- The skipped function was then run against the actual packaged helper using `scripts/native-folder-store-smoke.py`: native folder search, guarded PNG/two-page PDF previews, exact-keeper review, approval refusal, fixture-only Trash/byte-for-byte Undo, reference search and retired-search rejection pass. The owned fixture was removed after its helper exited; no global scan was created. This brings the verified total to 102 unique functions. The final package changes the helper's embedded VCS identity after the source checkpoint; the repeated probe against that exact binary also passes.
- This test coverage does not establish whole-application leak freedom, physical trackpad behavior or frame pacing.

## Live acceptance

CUA operated an isolated copy of the final package, `ebb Inspection Final QA.app`, using the existing owned six-file fixture. No real user files were removal targets. The app and its helper were closed after validation.

- Two PDF previews load into the existing paired cards. The left document accepts keyboard focus after a click: `=` changes the label to 1.5× and `0` restores Fit. The right document remains unchanged.
- After zooming, advancing from page 1 to page 2 resets the left preview to Fit while the right remains on page 1. Page 3 is reachable and disables Next at the boundary. The earlier handoff described Brief.pdf as multi-page; actual inspection shows it has one page. The three-page fixture used here is Archive report.pdf.
- Changing the selected match to Landscape.png loads independent photo previews. Zoom and drag move only the selected document; both scroll positions clamp at the image edge. Keep selections are unchanged.
- Native window-edge resizing narrows the comparison. The inspected image remains bounded, the other image refits, controls remain inside the cards and the relative-to-fit scale updates. `0` followed by Escape restores fitted previews and the All copies list in the same window. No preview/card overflow is visible in those settled captures.
- The earlier broad/reference paint defect reproduced on the preliminary candidate during the native broad search: right-side content was incomplete and later recovered. It remains open. Successful final photo/PDF flows are not evidence that this separate defect is fixed.
- Local CUA captures: `/tmp/ebb-preview-inspection-376-pdf-page3.jpg`, `/tmp/ebb-preview-inspection-376-photo-pan.jpg`, `/tmp/ebb-preview-inspection-376-narrow-restored.jpg`. Structured hashes, package identity and preservation checks are in `native-duplicate-image-inspection.json` beside this document.

These are settled-frame functional checks, not a motion recording or a physical trackpad test. No FPS, hang-free or whole-app leak-free claim is made.

## Preservation and cleanup

The 102 pre-existing comparison apps retain all 510 recorded file hashes. All six original live fixtures retain their hashes (6,810,914 bytes). Prepared376 and its final isolated QA copy pass strict deep signature verification. The QA copy has a different bundle identifier/environment, so re-signing changes its executable signature: disposable copies with signatures removed have identical code hashes, and the packaged helper bytes match exactly.

After all owners exited, the owned Swift scratch directory, owned Go build cache and rejected preliminary QA app were removed: 12,970 files with 1,422,876,672 allocated bytes counted before deletion. This is an artifact-allocation count, not a claim about net APFS free-space growth. Accepted comparison apps, final376 QA, six fixtures and local evidence captures remain available.

## Separate open issues

The broad/reference transition painting defect remains open; see [callback investigation](native-duplicate-paint-callbacks.md). The native file chooser observed in that investigation also needs a separate live acceptance run. Neither issue is closed by adding a preview viewport. Similar-image discovery, richer result presentations and the seven parent workstreams remain open.
