# Keep a Browse file review with its checked selection

Build **0.8.506 /752** keeps a pending file-detail review with the detail that requested it and the draft visible at the time. The title area identifies the Browse selections and the Clean up suggestions that enter a mixed review. If the selected suggestions need a fresh check, the same area directs the user to Clean up. The review action and exact location stay in place.

## Reproduction on 751

Two regressions held the review response after the native store sent its request. The first removed one of the checked files. The second closed the detail and reopened the same path. Build 751 accepted both responses, opened the old review and put it in the review queue. The newer draft or reopened detail was still visible behind the sheet.

Build 752 verifies the presenting detail, connection, scan and exact checked sets before submitting and after the response. A retired response is discarded through the existing review endpoint. Current selections and the reopened detail stay in place. A mixed draft also needs current suggestion data before submission. The same draft still opens normally while its source and selection remain current.

## Verification

The mounted checks cover a held first scan and its result handoff, a long file name at the compact detail size, mixed selection and suggestion-refresh failure in both appearances, and return from review to a scrolled native Browse table. The table frame, selected row, vertical offset and keyboard focus return together. The two held-review regressions check both the visible store and the exact prepare/discard requests.

All 44 focused XCTest cases passed. The broader review and planning run completed 144 XCTest cases with two opt-in skips and zero failures. All 58 Swift Testing cases in that run passed.

The signed helper check uses two distinct owned locations. The file selected manually has a Trash action, and the generated preview folder has a permanent-deletion proposal. The check reads the exact path, prepares the mixed review under the selected scan identity, discards it and verifies the file bytes, saved scan, empty queue and empty operation history.

The locally signed 752 app passed strict signature verification. Two isolated empty-profile starts reached connection readiness and mounted the first-use workspace. The helper exited after each app quit. The launch check was run alongside test verification and is functional evidence. Independent foreground input, compositor frame timing and the complete first-use journey on the same low-space volume remain open.

- [First-use light](../../dist/native/Comparisons/751-752/idle-light.png) and [first-use dark](../../dist/native/Comparisons/751-752/idle-dark.png)
- [Mixed review scope](../../dist/native/Comparisons/751-752/path-detail-review-ready-light.png) and [suggestion recheck](../../dist/native/Comparisons/751-752/path-detail-review-recheck-dark.png)
- [Signed helper checks](../../dist/native/Comparisons/751-752/packaged-checks.json) and [isolated launch observations](../../dist/native/Comparisons/751-752/isolated-launch.json)
