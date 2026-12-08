# Recheck an application when its saved review loses proof

Build **0.8.509 /755** could keep a rejected app review in Saved reviews. The helper already refused a changed file during execution. In the open native sheet, a second Return still sent a new approval and execution request. Separately, reopening a saved **Left behind** review selected the approval-only flow used by external clients, even though ebb had prepared the review for local confirmation.

Build **0.8.510 /756** retires the private proof when foreground execution establishes that the app inspection has changed. It clears approval, removes the review from the saved list, and rejects reopening, approval and replay with the same typed reason. The open sheet can still discard the review. Restoring the earlier file does not revive its review.

App reviews keep the recorded app path visible when a recheck is required. The open sheet replaces the original outcome with **App check required**, reports zero moved files, and offers **Back to Apps** or **Back to Left behind**. Confirmation stays disabled. Returning uses the recorded path and never selects a different installation based on its name.

Saved **Left behind** reviews now use the same local confirmation as the sheet that first prepared them. The helper still requires explicit approval and revalidates its private proof before any operation.

## Verification

- The previous Swift source sent two approval/execution pairs after two Return presses and classified a reopened Left behind review as client-owned. The updated mounted replay checked the same app title and exact path, the recovery label in both appearances, and only one request pair. A separate store test chooses the exact path among same-named copies and clears selection when the reviewed path is unavailable.
- The final linked Swift suite passed **118 XCTest and 11 Swift Testing cases**. Its one opt-in XCTest ran separately against the packaged helper. It reopened a generated Left behind review, moved its only selected preference to Trash, and restored the original bytes through its exact receipt. The earlier application bundle and its unselected helper file were preserved.
- All **30 Go packages** passed after serializing the run for available disk space. The app and HTTP packages also passed with the race detector. The signed packaged helper passed **17 inspection and cleanup checks**. The same-size replacement check shows that reopening, reapproval and replay after original bytes return all fail, operation history is unchanged, and the open sheet can discard the retired review.

An existing scroll-position test failed once in the first linked Swift run, then passed in isolation and in the final suite. The visual evidence is from mounted macOS sheets. The packaged probes verify the helper and native store using owned files.

[Before and after](../../dist/native/Comparisons/755-756/app-review-recovery.html) · [Packaged helper checks](../../dist/native/Comparisons/755-756/packaged-app.json) · [Native store replay](../../dist/native/Comparisons/755-756/packaged-left-behind.json)
