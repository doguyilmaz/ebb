# Start an app removal review with the app only

Build **0.8.588 / 834** selects only the reviewed application in a fresh Apps library check. Related files remain visible in the native outline. **Choose files** offers app-only, app and routine data, data-only, cache-only and recent document history scopes when available. Helpers, browser connections and other special relationships still require their existing individual choices. The removal flow keeps explicit choices across fresh checks of the same app, subject to revalidation.

The inspector separates the measured application and related-file sizes and uses the same two columns for live and saved-scan results. The footer names the effect of the current choice. The quieter utility row and the shared ebb selector distinguish app information, file filters and review. The window retains the outline and footer geometry through changes in filter and check state.

The live preset action checks that the selected installation is still current, the exact displayed check is ready and unexpired, the client is connected and no review is open. Saved-scan choices also check ownership of the selected library entry. These choices edit the draft. The existing exact-path review and approval flow controls moving files.

## Verification

An owned local library contains two identically named installations in different folders, a long accented and CJK title, measured settings and cache files, a near-match preference file belonging to the other installation, a background helper, recent history and an unrelated document. The existing 833 package includes three paths in its initial review, the app bundle, its cache folder and its preference file.

Both signed packages ran at 1200 × 792 in light appearance and 1380 × 900 in dark. The 834 review contains exactly one app bundle by default. Choosing **App and routine data** restores the three verified paths, and the same three remain selected after **Check again**. The preference file belonging to the other installation stays excluded. The review pane requires approval in every case. The replays discarded all reviews, recorded zero file operations on 834 and preserved the fixtures by content hash, modification time and inode.

The mounted regression suite passed **99 XCTest and 22 Swift Testing cases**. It includes the 610-point detail stress width, live and saved-scan states, both appearances, scroll frame continuity, check replacement, review recovery and exact preset paths. The first capture attempt used a missing output directory. Creating that directory before the final run also resolved the same fixture setup error seen on the baseline.

The signed 834 helper passed **17 checks**, including app and data review, reset, Trash and Undo on owned fixtures, and retained configuration references. Both bundles passed strict, deep signature verification. Spoken VoiceOver, large real app libraries and end-to-end performance remain separate acceptance runs.

The pointer replay also exposed two later refinements. The preset popover extended 67 points past the 1200-point window, and macOS drew a blue initial focus ring on the first preset and on the review header’s location-copy button.

[Light and dark captures](../../dist/native/Comparisons/833-834/comparison.html) · [Live checks in light appearance](../../dist/native/Comparisons/833-834/834-light.json) · [Packaged-helper checks](../../dist/native/Comparisons/833-834/helper.json)
