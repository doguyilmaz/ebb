# Native duplicate comparison — source checkpoint

Source: `e5c72d6` on `feat/native-redesign` (initial implementation `4ae171b`, adaptive layout `7752346`, scope correction `566a6ca`). **Prepared and live-verified comparison checkpoint: `0.8.62 /308`**, at `dist/native-refined/Prepared/0.8.62-308/ebb Refined.app`. Intermediates `306` and `307`, earlier `305` and normal `277` are preserved. [Structured package, test, fixture and live-QA evidence](native-duplicate-comparison.json) records the exact validation scope; the broader redesign remains open.

Duplicates now has a named native match list, equally sized kept/comparison panels, an in-pane enlargement action and the copies table. Groups remains available. Selecting a row changes only the comparison; Keep is explicit. Folder-scoped search uses the current scan and existing engine admission. Last-result scope/time remains distinct from next-search options. Starting/running/stopping feedback occupies a fixed region.

Explicit image and first-page PDF previews render natively outside the UI actor, bounded to 768 pixels and 32 MiB input. Reads require the engine stamp (device/inode/size/nanosecond timestamps/mode/link count), a no-follow descriptor chain, regular resident files and post-read validation. Older results request a new search. Preview never grants removal authority.

## Verified

- **24 focused tests passed**, including scope serialization, comparison versus keeper selection, refreshed-copy fallback, retained Groups preferences, pending preview ownership, native PNG/PDF rendering, changed-file/symlink/FIFO rejection, off-main-thread reads and existing verified-removal regressions.
- Layouts rendered in light/dark at 1112×704 and 1292×864. Tests assert equal heading baselines, at least two visible copy rows, column fit and unchanged native pane identities/frames across search states. The 1112 light and 1292 dark images were inspected.
- The layout test caught a 300-point column inside a 264-point viewport. Native tiling now fits the actual viewport. Paired header alignment and folder-bearing match subtitles were also corrected.
- The full native suite passed on the initial implementation: **752 passes** (518 XCTest plus 234 Swift Testing), two optional XCTest skips and zero failures. The skipped authored signed-universal fixture and owned-helper removal integration are not counted as passed. Log: `/tmp/ebb-redesign-313-full.log`.
- Final adaptive-layout refinement `7752346` then passed the **24 focused tests** again. A taller window increases both preview wells equally while retaining three complete copy rows; the minimum window retains two. Assertions use the native outline's actual visible rectangle and row bounds, and rendered heading positions confirm the preview area grew. Compare mode now describes selecting a copy instead of asking accessibility users to expand nonexistent group rows. Log: `/tmp/ebb-redesign-313-fit.log`.

![Minimum light comparison](images/redesign313-duplicates-1112-light.png)

![Larger dark comparison](images/redesign313-duplicates-1292-dark.png)

These are real native fixture renders, inspected after the final refinement. The fixture intentionally has no engine stamp, so the preview wells request a new search; these images do not prove live image/PDF loading.

## Validation history and limits

Two earlier full-suite attempts were interrupted by `No space left on device`; neither is a pass. Logs: `/tmp/ebb-redesign-312-full.log`, `/tmp/ebb-redesign-312-full-retry.log`. The subsequent 313 full run completed successfully as recorded above.

After processes drained, 432,984,064 allocated bytes of intermediate files were removed, followed by 92,672,000 bytes of remaining owned build/render artifacts and unchanged generated media fixtures. Prior lossless PCM compression saved 134,582,272 bytes. Existing apps/user data were preserved. The 312 test bundle was not retained. Run 313 rebuilt the suite and currently retains its owned cache for release packaging.

The `0.8.60 /306` release package was prepared and strictly deep-signature verified. Normal `0.8.31 /277`, previous `305`, and the authored installer fixture remained unchanged. In the isolated QA app, a full scan completed with 340 files. Selecting the authored media folder through NSOpenPanel returned `/private/tmp/...` while the scan recorded `/tmp/...`; Search again then displayed **“path is outside the scanned folder”**. No deletion was attempted. QA was closed and shutdown was confirmed by process inventory.

Correction `566a6ca` translates the selected descendant to the recorded root's spelling before sending the request. It does not resolve arbitrary symlinks or relax engine admission. **25 focused tests passed**, including both system-alias directions, root/trailing-slash handling, Unicode names, the actual serialized request, and rejection of sibling prefixes, traversal outside the root, relative paths and NUL. Log: `/tmp/ebb-redesign-313-scope-fix.log`. The correction was packaged separately as `0.8.61 /307`; `306` remains available as an intermediate comparison.

The `0.8.61 /307` package was then prepared and verified. Repeating the native folder-picker flow successfully searched the exact recorded `/tmp/.../Duplicate preview QA 313-2uh8rmms` scope. Two matches and 2.2 MB of extra copies were shown. Both authored PNGs rendered at 640×360; both PDF first pages rendered with “Page 1 of 1”. Native screenshots were inspected in the live window. In-pane enlargement, selection without changing the keeper, explicit keeper changes, and Groups/Compare selection retention worked. No removal was attempted, and QA was closed.

Live interaction also exposed two gaps: Escape restored the layout after focus entered the native match list but did nothing with navigation focus; swapping the keeper or returning from Groups discarded opened previews. Correction `e5c72d6` adds the window cancel shortcut only while enlarged, using the macOS 12.0-compatible nonoptional API. An eight-entry, 768-pixel bounded workspace cache retains only explicitly opened previews, keys them by engine result and file stamp, and evicts previous-result content even if the page was closed during refresh. It never initiates a file read. **29 focused tests passed** after the final correction, including synchronous warm restoration, LRU eviction, released image ownership, new-result/stamp isolation and oversized/unverified rejection. Log: `/tmp/ebb-redesign-314-interaction-final.log`.

The corrected `0.8.62 /308` package passed final live checks. Escape restored the copy list while the Duplicates navigation button retained focus. Both opened PNG previews remained visible through an explicit keeper swap and Groups/Compare round trip. Repeating the native folder picker and search produced the correct scoped result with a new timestamp and unloaded controls, proving the old displayed snapshots were invalidated. Both fresh PDF first pages then loaded; enlargement and Escape preserved them. Native window screenshots were visually inspected. Fast fixture searches did not permit observing all transient running/stopping states live; their fixed geometry is covered by mounted native tests.

After QA closed, strict deep signatures and stored fingerprints matched for versions305–308 and normal277. All four authored media files retained their recorded identities/hashes, and the installer fixture was unchanged. No private QA listener remained. No user-file deletion was attempted, and no production FPS or whole-app leak guarantee is claimed.

During disk pressure, 95 owned generated build files were losslessly filesystem-compressed with byte hashes verified, reclaiming 264,626,176 allocated bytes. After final validation, 432,009,216 allocated bytes of completed build outputs and 643,072 bytes of temporary renders were removed. The reusable SDK module cache (234,967,040 allocated bytes) and small authored media fixtures remain for further native work. No comparison apps were removed.

Multi-page PDF navigation was subsequently implemented in [0.8.69 /315](native-pdf-pages.md), with bounded per-page snapshots/cache and explicit pending packaged-app live QA. Perceptually similar images, semantic/nonidentical PDF comparison, selected-file-versus-folder search, arbitrary unscanned locations, cloud/disconnect rules and reference parity remain open. The stronger brand/design request also remains open: equal panels alone are not final acceptance.
