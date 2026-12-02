# Returning to an exact-copy comparison

The baseline is ebb 0.8.618 (864). Its signed desktop opened a real saved scan with 2,400 copies of a PNG in separate project folders. The helper verified a single identical-content group and recorded a file stamp for each copy. An accessibility probe addressed the review checkbox by the full path of the comparison copy and counted all 2,400 rows in the native outline. It changed the selection, visited Storage and returned to the same match four times per session.

In the baseline, changing the review draft rebuilt the All copies outline, even though its membership and order stayed the same. The main-thread profile also found the row renderer preparing every folder caption again after returning to Duplicates. The revised outline retains the row objects for these edits. Each displayed row derives its label from the common folder information for the current match. Filters that change membership still rebuild the outline. File paths, keeper choices and review eligibility continue to come from the recorded copies.

The baseline restored a previously opened photo at Fit after the user had zoomed to 1.5× and visited Storage. The new desktop keeps the zoom and normalized center with the cached photo. The existing eight-image, 32 MiB cache bounds apply. Zoom and pan take no disk access to restore. Evicting the bitmap also retires its inspection position.

Eight alternating measurements compared the previous folder formatter with the new formatter on a 2,400-copy match. Median process CPU for the first eight visible captions fell from 74.39 ms to 5.34 ms. Reusing the folder context took 0.022 ms for eight captions. A separate comparison checked the full and abbreviated captions for 3,900 paths across 600 folder arrangements. Every caption matched. [CPU samples and parity counts](../../dist/native/Comparisons/864-865/captions.json).

The mounted AppKit regression changes the keeper and the review checkbox at row 1,000, checks the selected row and scroll offset and switches between All copies, In review and Staying. The image inspection test restores both coordinates after a pan, checks that restoration requests no new image detail and verifies Fit. Cache tests cover a higher-resolution replacement, different files, PDFs and eviction. [List tests](../../macos/Tests/EbbDesktopTests/DuplicateOutlineTests.swift) · [Inspection tests](../../macos/Tests/EbbDesktopTests/DuplicateImageInspectionTests.swift) · [Cache tests](../../macos/Tests/EbbDesktopTests/DuplicatePreviewCacheTests.swift).

## Packaged desktop

Three fresh sessions per build used the same saved scan. The order was 864, 865, 865, 864, 864, 865. The probe timed the Duplicates button press until the comparison checkbox for the expected file reported the expected state. It also read the checkbox on the corresponding outline row. Each session visited four times and changed the draft nine times. All 2,400 source files and the three saved scan and duplicate records retained their inode, modification time and SHA-256 after every session. [Session measurements](../../dist/native/Comparisons/864-865/navigation.json) · [Packaged probe](../../dist/native/Comparisons/864-865/PackagedCopyProbe.swift).

| Median | 864 | 865 |
| --- | ---: | ---: |
| First visit, three sessions per build | 334 ms | 282 ms |
| Return from Storage, nine visits per build | 212 ms | 140 ms |
| Change a copy’s selection, 27 changes per build | 26.8 ms | 24.4 ms |
| Desktop CPU time over four round trips | 1,834 ms | 1,392 ms |
| Desktop physical footprint after settling | 63.3 MiB | 62.9 MiB |
| Helper CPU time over four round trips | 19.2 ms | 20.2 ms |
| Helper physical footprint after settling | 14.1 MiB | 15.1 MiB |

Both packaged builds opened the same fixture photo at Fit and zoomed it to 1.5×. After visiting Storage, 864 returned to Fit. Build 865 restored 1.5× and accepted an explicit Fit. A separate native comparison mounted the workspace five times per session. Both builds materialized four row views for 2,400 copies. On 865 the review selection and the photo zoom survived every return. These measurements cover native layout and accessibility readiness. Display presentation timing and long-session memory growth remain open. [Zoom replay](../../dist/native/Comparisons/864-865/zoom.json) · [Mounted workspace samples](../../dist/native/Comparisons/864-865/mounted.json).

In a separate short idle test, median desktop CPU over three seconds was 10.6 ms on 864 and 19.2 ms on 865, with physical footprints of 40.7 and 40.5 MiB. Each build had two measured launches after warm-up. The first attempt rejected an idle interval on a loaded host. The recorded comparison allowed eight seconds after observing the helper and checked that idle sampling began at least three seconds after the workspace was ready. The short sample does not establish an idle CPU trend. [Packaged idle samples](../../dist/native/Comparisons/864-865/idle.json).

All 1,288 XCTest cases passed, including eight run separately with their opt-in fixtures, alongside 384 Swift Testing cases. Both affected Go packages passed. The packaged helper exercised duplicate review, refusal after the keeper changed, Trash and exact-byte Undo in a dedicated fixture. Comparison metadata renders matched pixel for pixel at 1,112 and 1,292 points wide in light and dark appearances. [Verification record](../../dist/native/Comparisons/864-865/verification.json) · [Light](../../dist/native/Comparisons/864-865/metadata-light.png) · [Dark](../../dist/native/Comparisons/864-865/metadata-dark.png).

Cleanup removed 4.10 GiB of temporary build, fixture, profiling and cache files. A further two launches of the signed app exercised automatic cleanup with a different fixture TMPDIR. After the app and helper exited, the generated domain’s preferences, caches and AppKit window state were absent, including in the system user temporary directory. Both comparison apps remain available. [Finder comparison](<../../dist/Compare Apps/05 Önce ve sonra/864-865>).
