# Overlay for similar photos

Build **0.8.470 /716** adds **Overlay** under **Duplicates → Similar images**. It fits the reference and candidate into one frame and reveals each side with a draggable divider. The two filenames identify the sides. The native slider provides the same adjustment from the keyboard. Selecting a different candidate starts a new pair at the center. Closing Overlay returns to the existing side-by-side comparison and its zoom state.

The result owner checks both recorded file identities together before and after decoding. A different candidate, changed file or retired catalog cannot publish a partial pair. Each decode uses the existing inspection limit of 2,048 pixels on its longest side. The AppKit divider updates layer geometry using the already decoded images. The comparison is read-only.

## Compare builds 715 and 716

Open a folder of visually similar photos in both builds through [the comparison catalog](native-comparison-catalog.md). Select the same reference and candidate at the same window width. In build 716, choose **Overlay**, drag horizontally, then choose another candidate. Switch back to side by side and verify the original controls and file labels. Light and dark views of the mounted comparison are under `dist/native/Comparisons/715-716`.

The mounted native test holds the paired read, checks that the labels and divider control stay in place, then sends an AppKit drag event in both appearances. It verifies the clip and both image origins, the independent opaque background and the displayed divider position. Ownership tests reject reversed, identical, unrecorded and multi-page requests before the helper is called.

The prepared app passed strict signature verification. The packaged helper returned both 512 × 384 fixture previews, refused the pair after an atomic replacement and refused it again after ending the search. The fixture kept the original file bytes through comparison and verified that there was no review or global scan. The signed Similar PDFs fixture and six bound-scan and duplicate controls passed separately.

The full Swift run completed with 1,126 XCTest cases, seven environment-gated skips and zero failures. Its 355 Swift Testing cases all passed. The photo and PDF helper-backed probes ran separately against the signed package.

All 30 Go packages passed the full rerun at two-package parallelism. An earlier full run missed the starting FSEvents path in `TestReplayIncludesTheHistoryChunkAtTheSavedCursor`. The isolated test passed five times before the full rerun. This checkpoint leaves the journal implementation and its assertions as tested.

The owned photo smoke run took 1.73 s wall time and 0.60 s of summed user and system CPU. `/usr/bin/time -l` reported 142.3 MiB maximum RSS for the smoke command and its test process. These are smoke runner measurements. Foreground pointer frame pacing, desktop-only memory and CPU, VoiceOver, battery and leak measurements remain open.
