# Recheck a selected app from file details

Build **0.8.565 / 811** shows the latest check time in **Apps → Library → File details** and offers **Check again** there. File details become read-only while the earlier result is being refreshed. Users can stop the check or read the reason if it fails. A successful refresh keeps the current file open when the application, exact path, file observation revision and recorded relationship all agree. A changed or missing observation returns to the current list. The refreshed draft keeps only the earlier selections confirmed by the new check.

The check line names earlier selections that were cleared even if the displayed file itself stayed the same. The notice opens the existing selection-changes view and returns to the current file evidence. The date is the time ebb received the check. Related files in saved disk scans have their own evidence source.

## Verification

50 focused XCTest cases passed, including current and read-only file details at 610 points in both appearances. The proof test covers an unchanged observation, different app identity, replaced file revision, absent evidence and a canonically equivalent path with different bytes. Returning from file details uses the current outline node.

Signed builds 810 and 811 ran with the same isolated app fixture at 1200 × 792 in dark appearance and 1380 × 900 in light appearance. Build 811 kept the preference details open after an independent cache replacement, cleared the cache selection, and showed the exact cache location and reason. Replacing the preference with a byte-identical file at the same path retired its details and cleared its selection. The prepared review contained only the recorded app bundle. Discard emptied the review queue, and both fixture runs ended with matching content digests, fixed window bounds and an empty operation history.

The packaged helper passed 17 checks, including exact app removal and Undo in its disposable fixture. The optional configuration-reference check had compared a temporary-path alias with the canonical path returned by the helper and failed on both original packages. The script now resolves its fixture root before recording expected paths, and the optional check passed with the signed 811 helper.

The foreground comparison covers installed apps in the live library. Physical frame timing, spoken VoiceOver and the Left behind details route remain open.

[Foreground comparison](../../dist/native/Comparisons/810-811/comparison.html) · [Desktop verification](../../dist/native/Comparisons/810-811/native-checks.json) · [Helper verification](../../dist/native/Comparisons/810-811/engine-checks.json)
