# Stable workspace geometry

November 16, 2026. User constraint: loading and navigation must not jump, slide, bounce or overflow. Optional transitions must preserve geometry. This checkpoint addresses three reproduced changes in layout, not whole-app design acceptance.

Delivered as **0.8.89 /335**, source `57863a6`, with strict deep signature verification. The prepared application and isolated sandbox QA copy match that source; all 61 earlier distribution bundles are unchanged.

## Reproduced and corrected

- Live 0.8.88 /334: enlarge the Duplicates comparison, then Search again. The new result rebuilt the page and discarded its local expansion state, shrinking the previews and returning the copies table. Expansion now belongs to the retained presentation owner. Result replacement still invalidates removal choices and preview ownership; it does not extend removal authority.
- Mounted workspace: toggling loading moved the footer location from x=104.16 to x=120.33. The progress indicator now has a permanent 12-point slot and exists only while loading. The same mounted test now passes.
- Mounted Duplicates: a refresh failure inserted a new message row and moved the comparison headings down approximately 26 points. Error feedback now uses the existing status row with a short label and Details popover containing the full selectable message.

## Verification

- 21 related XCTest functions passed, zero failures: comparison, metadata, refresh, independent-folder layout, Browse pending layout, default-window layout and workspace loading.
- Refresh tests retain the same mounted host and change running/result/error state. Enlarged results are checked in light/dark at content widths 1112 and 1292; both captions remain inside the pane, their rendered ink positions stay fixed, and the user can still return to the copies table.
- Vision word boxes varied by approximately two points in one render even though the painted text stayed put. The regression compares actual rendered ink edges after locating the text, rather than weakening the tolerance to accommodate OCR boxes.
- Browse tests cover Rings, Blocks and Columns, including expanded charts and pending folder loads. Default storage still has no outer scroller at the supported minimum window size.

## Live native verification and cleanup

- In 335, selected the three-page PDF fixture, enlarged comparison, then Search again. The completed search changed from 15:08 to 15:18 while both preview rectangles and captions retained their enlarged geometry; the copies table stayed hidden. The same action had collapsed the pane in 334.
- Navigated through Browse, Cleanup, Apps and Settings, then returned to Duplicates. Expansion and the selected PDF remained intact. Escape restored the copies table. These pages' observed settled states fit the 1200-wide native window without content escaping its boundaries. This is not a frame-by-frame or every-state overflow certification.
- The saved full scan stayed at 356 files and 10:17:53. No cleanup/removal operation was performed. The normal app/service and existing Preview process were not changed.
- QA remains open on 335. Removed only the completed scratch build after verifying no open files: 899,035,136 allocated bytes. All 2,288 tracked/evidence files and all 62 retained app bundles were unchanged by cleanup. Machine-readable package and cleanup evidence accompanies this note.

## Follow-up

The Settings footer has conditional spinner and changing Save-label widths that warrant the same mounted transition checks. This source observation is not yet a measured or corrected bug. Whole-app frame-time profiling, complete overflow coverage and broader redesign acceptance remain open.
