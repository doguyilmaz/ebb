# Keep cleanup recovery tied to the selected record

| Before | After | Why |
| --- | --- | --- |
| **Open Removed files** selected the first loaded outcome if the preferred receipt was on an older page. The substitute stayed selected after the intended record loaded. | **This cleanup** keeps the intended item’s name and original path visible while the record is missing. **Load older** can bring that exact receipt into the inspector. | Another item from the same cleanup can have a different outcome and recovery action. |
| The result row described Finder recovery. Only a receipt with a history-save warning had a direct Finder button. | **Show in Trash** is available next to the outcome whenever the helper recorded an absolute Trash location. The summary still leads to **Removed files** for a restorable receipt. | The result gives the user a direct way to locate the exact file and a separate route to the verified Put back action. |

The result shortcut uses the receipt’s operation, cleanup and file identity. A refresh that can no longer supply the requested record leaves the original path visible. Nothing else becomes selected automatically. Selecting another row or returning to **All history** retires the request. Reused identifiers with a different Trash identity do not match. The helper still authorizes and verifies any restore.

## Verification

The regression against 661 reproduced two failures. The first page selected a completed deletion; loading the older page kept that selection even after the intended Trash receipt appeared. The new checks cover the initial miss, older page, source replacement using the same receipt ID, and explicit selection. Mounted checks exercise the pending and loaded inspector at 1,112 and 1,292 points in light and dark appearance. The same table and its bounds survive the transition.

Two foreground runs used a signed copy of **0.8.416 / 662** with a separate bundle identifier and the byte-identical packaged helper. Each started from Storage and opened Browse → North Projects → Review Copy.mov. The displayed review listed one file at the exact North path. The first run used **Show in Trash**, which brought forward a Finder `.Trash` window containing `Review Copy.mov`. Finder did not expose the selection URL. **Open Removed files** showed the exact original path, and **Put back** restored it with the matching Undo receipt.

The second run added 250 synthetic refused records to the owned log after moving the file. The packaged helper confirmed that its first page contained only those records. The live **This cleanup** inspector showed the requested North path and the older-record guidance before loading the next page. **Put back** appeared after **Load older** resolved the original receipt. The restored North file, the same-named South file and the unrelated Studio Master matched their original SHA-256 fingerprints after both runs. Both owned helpers exited.

The complete Swift suite passed 1,073 XCTest and 333 Swift Testing cases. Seven optional XCTest cases were skipped. Builds 661 and 662 passed strict signature checks, and the 662 helper passed all five packaged bound-scan smoke checks. The live run used Accessibility controls and verified recovered contents and receipts. Display presentation pacing and spoken VoiceOver ordering remain open.
