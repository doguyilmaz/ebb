# Distinguish same-named apps and return to the restored installation

In signed build **0.8.557 / 803**, the Apps library showed two **Harbor Studio** rows with the same **Applications** location. The fresh detail check showed different versions and the review used the correct path. After putting back both reviewed items, **Back to Apps** selected the other Harbor Studio.

Build **0.8.558 / 804** shows the distinguishing bundle filename or location in List, Icons and the app header. When the filenames match, the library walks up the shared path suffix until it can name the differing location. The cue stays available when searching narrows the results to one app. The check status has a separate line. Selection still uses the exact stored path.

A completed bundle restore from an Apps library review reads its current library catalogue. A complete result must match the path and the app identifier recorded by the helper for the original bundle. Only the originating history visit and connection can apply that selection. App details runs its normal fresh file check when the user returns. Old receipts without a bundle identifier and data-only restores remain usable. The extra lookup does not authorize file changes or replace the helper's restore verification.

## Verification

- The signed desktop completed three full routes with two generated same-named app bundles and eight other fixture files. Cases used List at 1380 × 900 and 1200 × 792 in dark appearance and Icons at 1200 × 792 in light appearance. The observed window bounds stayed fixed throughout each route.
- The helper prepared exactly two Trash targets for explicit approval, the app bundle and its preference. The cache, personal history and conflicting LaunchAgent stayed outside review. The displayed service evidence explained that its program points to another app. After executing the two approved moves, the other installation and the remaining files kept their bytes and inodes. Restoring the app first left the preference in Trash. Restoring the preference separately returned all ten fixture files to their original paths with their original inodes and SHA-256 values.
- Back to Apps selected the restored **2.4.1** app and verified its current file check in all three runs. The paired 803 replay selected the **1.8.0** neighbour after both restores. All owned helper processes exited. None of the runs made a disk scan or launched a fixture application, and the conflicting service was never registered.
- Strict local signature verification, 24 XCTest cases and nine Swift Testing cases passed. Mounted tests cover same-named rows and tiles, status-independent geometry, different directories with the same filename and retention of the distinguishing text during search. Store tests cover a different identifier at the same path and leaving the workspace while the catalogue request is pending. The Go `app`, `clean` and `server` suites passed. The packaged helper passed 17 installed-app and four earlier-installation checks.

The live comparison used local app bundles in a disposable profile. The different-volume labels were verified in the model tests. Spoken VoiceOver, actual Finder navigation and physical frame pacing remain separate checks.

[Live comparison](../../dist/native/Comparisons/803-804/index.html) · [Run evidence](../../dist/native/Comparisons/803-804/journeys.json)
