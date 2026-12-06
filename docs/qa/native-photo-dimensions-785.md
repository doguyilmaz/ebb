# Show the original pixel dimensions in Similar images

Build **0.8.539 /785** adds a pixel-dimensions row to the file details in Similar images. Side by side and Overlay use the same row. It shows the original encoded dimensions supplied with the guarded preview, even when the preview bitmap is smaller. The row keeps its place while the image is being read. When the preview is unavailable the row shows a dash and exposes that state to accessibility.

The side-by-side row reads dimensions only from the exact loaded request, including its file stamp and search observation. Upgrading the preview resolution keeps the same source dimensions. Overlay reads both values from the same verified pair it paints. It retires that pair when the candidate changes. The comparison still operates as a read-only visual search.

## Verification

- Both signed builds walked the native folder and reference file pickers using three generated PNGs with the same name. In 785, the reference read 1536 × 1152 and the first candidate read 1024 × 768 in both views. Stepping to the next candidate in Overlay retained the reference and replaced the candidate value with 960 × 720. Both main-window bounds matched at the observed checkpoints. The 35 fingerprinted fixture and scan files were unchanged and both owned helpers exited.
- The 852-point light and dark replays verify that an unavailable candidate cannot display the reference dimensions. The 630-point Overlay verifies two distinct values after a held pair read, while its roles, paths and slider remain in place. A cache test rejects the existing dimensions for a different file, a replacement at the same path and a new search observation.
- All 41 focused XCTest cases passed. The photo test with the packaged helper verifies source dimensions above the thumbnail's pixel limit, rejects changed, unowned and retired files, and confirms the original fixture bytes before its deliberate replacement check. The packaged PDF test verifies the existing ordered page comparison. Both helper fixtures were removed after shutdown. The bundles passed deep strict local signature verification.

The foreground check covers one viewport and appearance. The mounted data cover both appearances. The figures measure file dimensions and preserve layout at the observed checkpoints. Physical frame pacing and spoken VoiceOver remain open.

[Signed app comparison and mounted captures](../../dist/native/Comparisons/784-785/comparison.html) · [Foreground replay](../../dist/native/Comparisons/784-785/live.json)
