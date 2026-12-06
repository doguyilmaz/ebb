# Duplicate copy metadata at the point of choice

November 16, 2026. Sources `d68fe59`, semantic correction `b9a7890`, and accessibility correction `25ecdb3`. Advances workstreams 1, 2 and 5 without closing their broader scope.

## User-visible change

Every file row in Compare and Groups now shows its recorded recoverable space and modified day beside the Keep action. The complete recorded date/time is available in the tooltip and accessibility value. A missing date stays an em dash with “Not recorded”; zero recoverable space remains zero. The two existing text lines and row height are retained. This lets the user compare more than the two currently previewed copies without opening each file or another detail panel.

Native table virtualization remains in place. The flexible filename column gives room to a fixed 140-point metadata column; Keep and Finder remain inside the viewport. Action lookup now uses the keep-column identifier instead of a numeric position, so insertion cannot redirect keep updates to the metadata cell. Displaying metadata does not select a keeper; only the existing explicit Keep action changes the review choice. No file access, preview loading, matching algorithm or removal authority was added.

## Verification

Final corrected-source run `/tmp/ebb-duplicate-metadata-352-final.log`: **38 native XCTest functions passed**; the initial350 run also passed. Coverage includes both supported test widths and light/dark appearances, readable metadata bounds, visible Keep/Finder controls, exact path identity, explicit keeper behavior, reused cells with missing dates/zero recoverable space, 2,000-copy virtualization, stale actions, broad/reference results, comparison enlargement, refresh/error stability and preview/cache lifetimes.

The new broad/reference test changes both the presentation and file contents, unlike the earlier same-group identity test. Sixteen transitions across two widths and two appearances check the actual native action cells before a rendering capture; OCR then verifies both preview headings and metadata. Baseline unmodified production code passed this stronger check (`/tmp/ebb-duplicate-actions-350-before.log`). It therefore does **not** establish the cause or resolution of the separate live first-paint observation.

## First-paint investigation remains open

Build349 live broad → reference search showed complete headings and preview metadata, but the first post-action capture omitted the copies table’s right-side action drawing. This narrows that particular observation to row controls, while previous captures also omitted other content. Actual UI frames cannot be inferred from screenshot timing. No timer, forced redraw, clipping change or hosting-wrapper experiment was added; neither this metadata feature nor passing offscreen tests is claimed to fix live first-frame painting.

## Packaging and live checks

Prepared **0.8.106 /352**, source `25ecdb3`, at `dist/native-refined/Prepared/0.8.106-352/ebb Refined.app`. Release Swift build completed in 60.53 seconds; app/helper strict signatures pass. The packaged bound-scan smoke passes. All 78 earlier comparison bundles retain the same 390-file sets and hashes. The six owned PNG/PDF fixtures are unchanged. No removal was performed.

## Semantic correction before final delivery

During final wire-contract inspection, `dupes.Copy.Bytes` was verified to be `Tree.Reclaimable`, not total allocated file size: shared blocks retained by another copy reduce the amount. The existing preview caption had called it “on disk”; the first350 metadata package inherited that misleading label. The final version corrects both places to “recoverable”, with an explicit tooltip about estimated freed space and shared blocks, and documents the Swift wire field. Logical content size remains in the group’s “each” summary. Build350 is preserved as an intermediate comparison, not the final recommended version. The fixture uses different per-copy recoverable values from the common logical size, so tests check the distinction directly.

The retained caption implementation was moved into its own `DuplicateCaptionView.swift` file while correcting the label; the representable and its 38-point size contract remain unchanged. Final production source is `25ecdb3`.

A focused accessibility assertion then reproduced a separate AppKit behavior in351: `NSTextField.accessibilityValue()` returned its abbreviated visible date despite `setAccessibilityValue` receiving the complete timestamp. The final implementation uses a focused date-label subclass that explicitly returns the recorded timestamp. Reuse with an unavailable date is also checked, preventing a previous file’s timestamp from leaking into the accessible value. The failed baseline is `/tmp/ebb-duplicate-accessibility-351-tests.log`;351 is retained as an intermediate checkpoint.

Final 38-test run includes direct assertions of the native date field’s accessibility value and recoverable-space label. Both supported widths and appearances still pass after the more accurate “recoverable” wording. No failed assertions were weakened.

Live352 native QA verifies the corrected “recoverable” wording in both preview captions and copy rows in Compare and Groups. The accessibility tree exposes complete timestamps (including time) while the visible row retains its concise day. The explicit Keep action and refreshed broad results were verified in350, and final38-test coverage retains those checks after the label/accessibility corrections. VoiceOver audio itself was not run. The final capture showed complete controls, but one successful capture does not close the earlier first-frame concern.

Owned Swift scratch and Go cache were removed only after terminal build/test results, no process references/open files and directory-identity checks. No source, current QA fixture or comparison bundle was removed. [Machine-readable package evidence](native-build-352.json).
