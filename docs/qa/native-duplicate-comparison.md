# Native duplicate comparison — source checkpoint

Source: `566a6ca` on `feat/native-redesign` (initial implementation `4ae171b`, adaptive layout `7752346`). **Corrected package in progress after a reproduced live-QA failure.** The latest fully verified comparison remains `0.8.59 /305`. Intermediate `0.8.60 /306` is preserved; its package/signature passed but its scoped-search live-QA gate failed.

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

## Incomplete gates

Two earlier full-suite attempts were interrupted by `No space left on device`; neither is a pass. Logs: `/tmp/ebb-redesign-312-full.log`, `/tmp/ebb-redesign-312-full-retry.log`. The subsequent 313 full run completed successfully as recorded above.

After processes drained, 432,984,064 allocated bytes of intermediate files were removed, followed by 92,672,000 bytes of remaining owned build/render artifacts and unchanged generated media fixtures. Prior lossless PCM compression saved 134,582,272 bytes. Existing apps/user data were preserved. The 312 test bundle was not retained. Run 313 rebuilt the suite and currently retains its owned cache for release packaging.

The `0.8.60 /306` release package was prepared and strictly deep-signature verified. Normal `0.8.31 /277`, previous `305`, and the authored installer fixture remained unchanged. In the isolated QA app, a full scan completed with 340 files. Selecting the authored media folder through NSOpenPanel returned `/private/tmp/...` while the scan recorded `/tmp/...`; Search again then displayed **“path is outside the scanned folder”**. No deletion was attempted. QA was closed and shutdown was confirmed by process inventory.

Correction `566a6ca` translates the selected descendant to the recorded root's spelling before sending the request. It does not resolve arbitrary symlinks or relax engine admission. **25 focused tests passed**, including both system-alias directions, root/trailing-slash handling, Unicode names, the actual serialized request, and rejection of sibling prefixes, traversal outside the root, relative paths and NUL. Log: `/tmp/ebb-redesign-313-scope-fix.log`. The corrected `0.8.61 /307` package is being prepared separately; `306` remains available as an intermediate comparison.

Corrected-source live QA is still required: scoped search, private image/PDF loading, enlargement/Escape, selection/Keep and both views; final package/signature/source evidence. No production FPS or leak guarantee is claimed.

Perceptually similar images, multi-page PDF comparison, selected-file-versus-folder search, arbitrary unscanned locations, cloud/disconnect rules and reference parity remain open. The stronger brand/design request also remains open: equal panels alone are not final acceptance.
