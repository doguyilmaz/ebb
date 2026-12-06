# Return to the installation recorded in an app review

Build **0.8.574 /820** keeps the reviewed app name and full location visible when the current Apps library cannot resolve the installation. An explicit selection opens an independent app check. Refresh can select the recorded installation when its exact path and bundle identifier match, at which point the normal fresh inspection runs.

The helper now records the application identifier on the whole review, including when the choices contain only data. Earlier saved reviews use the bundle item’s recorded identifier when present. Records without an identifier retain exact-path lookup. This metadata is for recovery and presentation. The helper’s inspection proof and file checks still control execution.

A second issue appeared while testing recovery. Cancel could reply that an inspection had already failed and had no report, while the desktop still waited for cancellation. The desktop accepts that terminal state for the matching request. An unfinished or mismatched acknowledgement still blocks the next check.

## Verification

The earlier mounted view selected the first same-named app after the requested installation disappeared. The updated mounted check requires the reviewed path, the unavailable state and an empty selection. State tests cover a different identifier at the exact path, search changes, the matching app returning with a newer version, and an explicit selection of a different app.

Both signed builds used two local **Harbor Studio** bundles and a known preference file. The app moved outside the library after the data-only review was prepared. The helper rejected the stale review with zero operations. After refresh, 819 opened the remaining **1.8.0** installation. Build 820 kept the original path visible and left the replacement at that path unselected. Returning the original **2.4.1** app allowed a fresh check and a new unapproved review for exactly its preference file. Discard left zero operations and the original test files matched their inode and content digests. No fixture app was launched.

All 30 Go packages and 17 packaged-helper checks passed, including inspection, review, reset, removal, restoration and configuration references. The full Swift run before the final cancellation-acknowledgement fix reported 1,247 XCTest cases with eight conditional skips and zero failures, plus 376 passing Swift Testing cases. On the final source, 98 focused XCTest and 42 focused Swift Testing cases passed, including cancellation, library, review and restore. The live replay covers a local Apps library and the real helper lifecycle. Cross-volume and cloud-hosted applications, spoken VoiceOver and frame timing are outside this fixture.

[Signed walkthroughs](../../dist/native/Comparisons/819-820/walkthrough.json) · [Packaged helper checks](../../dist/native/Comparisons/819-820/packaged-app.json) · [Finder comparison](<../../dist/Compare Apps/05 Önce ve sonra/819-820>).
