# Storage map and readable item list

Source `92fd778`, comparison candidate **0.8.70 / 316**. This is an incremental landing-screen composition and interaction checkpoint, not acceptance or completion of the broad redesign. [Structured evidence](native-storage-map-list.json).

## Behavior

The scan location is now the primary heading, with Storage as its smaller context label. The landing map shares its existing space with the five largest immediate items. The native list preserves each item's original chart palette slot when sorting by size; tied sizes retain source order. Rows show a readable name and on-disk size, with aggregates explicitly marked as grouped. The chart retains its existing readable diameter at the supported minimum window size. No scrolling container is added to the default landing pane; optional scan details and in-pane chart expansion remain available.

Hovering a row identifies the matching chart region. Hovering a chart descendant identifies its top-level row. Feedback uses the existing weak native receiver leases, without publishing SwiftUI state on mouse movement. The view owns one hover context; disabled, replaced and detached views retire their bindings. A transient narrow layout hides the companion list, clears its hover and gives its width back to the map.

Folder rows open the exact folder; file rows use the existing inspector route. Aggregate rows open the real parent listing, never a synthetic summary path. Accessibility labels include name, size and action purpose. These changes introduce no scanner, file-reading, deletion or service-control authority.

## Verification

- Final broad suite: **548 XCTest + 235 Swift Testing = 783 successful functions**, two optional XCTest skips, zero failures. Log: `/tmp/ebb-storage-322-full-final.log`. Skips are not counted as passes.
- Eight landing combinations cover simple/dense data, light/dark appearance, and 1112 × 704 / 1292 × 864 content sizes. All were rendered and visually inspected. Tests verify no default NSScrollView, map width and height of at least 360 points, visible list rows of at least 200 points, no chart/list overlap, required labels, and heading ink aligned within one point.
- Existing Settings tests recheck the user's paired-container concern: the rendered top/bottom edges of What stands out and Scan behavior remain aligned in both appearances at 1112- and 720-point widths. No Settings product change was needed in this checkpoint.
- Native interaction tests cover ranking/color identity, folder/file/aggregate routing, descendant highlighting, stationary-input deduplication, changed-context retirement, disabled actions, transient narrow layout and release after draining AppKit's autorelease pool. This is component lifetime coverage, not whole-app leak certification.
- With 240 chart regions and 1,000 row-hover transitions, final native update work measured median **0.418 ms**, p95 **0.434 ms**, and **zero additional geometry builds**. This measures callback/state work with reduced motion, not raster/compositor time, physical input latency or FPS.

The retained images are mounted native views with authored data, not packaged-app screenshots.

![Dense landing, light](images/storage322-storage-dense-1112-light.png)
![Dense landing, dark](images/storage322-storage-dense-1112-dark.png)
![Simple landing](images/storage322-storage-default-1112-light.png)
![Larger landing](images/storage322-storage-dense-1292-light.png)

## Investigated verification failures

An initial lifetime assertion ran before AppKit's autoreleased click objects drained. The same retained-row/weak-owner check passes after an explicit autorelease-pool scope; no product memory-leak fix is claimed for that test correction.

OCR reported approximately three points of heading offset even though retained light/dark pixels showed top edges at 141 / 141.5 points. Heading alignment now uses actual contrasting pixels, with a stricter one-point bound, while OCR still verifies all required labels. This preserves the layout requirement instead of increasing its tolerance.

The broad run also reproduced two existing Duplicates verification problems: full-window OCR dropped the final letter of the visible disabled Review extra copies button, and the cropped PDF footer recognized visible `of 120` as `ot 120` in dark appearance. The [duplicate render](images/storage322-duplicates-1292-light.png) and [PDF render](images/storage322-pdf-pages-100-dark.png) were inspected. Recognition now uses the actual footer, plus a narrower total-count region only if necessary; literal expected labels remain mandatory. Paired duplicate headings use the same rendered-pixel alignment check. No Duplicates product-layout fix is claimed. Failed/intermediate runs remain separate from the final passing run.

## Delivery and remaining checks

Release packaging and strict/deep signature verification passed for candidate316. Normal277 and previous314/315 fingerprints and signatures were rechecked unchanged. The candidate lives at `dist/native-refined/Prepared/0.8.70-316/ebb Refined.app`; it was not launched or installed over the normal target. Identity-checked release/render intermediates totaling 117,399,552 allocated bytes were removed after retaining the selected renders. Reusable debug/SDK caches and all comparison apps remain. Details are in the structured evidence. No user-file removal or live service action was executed.

CUA again returned **`Computer Use server error -10005: cgWindowNotFound`** for already-running Finder before any QA launch. Packaged-app pointer/keyboard behavior and physical smoothness remain unverified. The isolated QA copy remains closed at 315; update it to the newest prepared candidate when native capture returns, then replay Storage row/chart hover, Tab/Return, expand/Escape and narrow/restore, alongside the pending Apps → Helpers and PDF navigation/keeper/Groups journeys.

Stronger product-wide brand/composition, Cleanup wording, broader reference functionality/ownership, similarity and arbitrary-file/location duplicate workflows, cloud/external safety and whole-app performance/leak assessment remain open. Preserve the full goal; this companion list is not the final redesign.
