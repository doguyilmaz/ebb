# Keep retained locations visible during review searches

Build **0.8.526 /772** reset the Apps list of outside locations after the first filtered frame. The same delayed reset affected the cleared-selection list. In Duplicates, requesting a new kept-location search removed the earlier rows while the background match was pending, then clamped the viewport to the top.

Build **0.8.527 /773** applies the scroll reset to the displayed result. The Apps and cleared-selection lists keep the same native scroll view and open a new query at its first match. Scrolling after that frame keeps the new position. Duplicates keeps the previous locations and position while the worker searches, labels the pending state, then opens the accepted result at its first match. The existing keeper and left-unchecked markers, path copy actions, and original review scope remain available.

## Mounted verification

- The Apps replay uses a 720 × 474 point window in dark appearance for outside locations and in light appearance for selections cleared. The baseline overwrote the following scroll in both. The candidate starts the result at the first match, keeps the following scroll, and preserves the viewport bounds.
- The Duplicates replay uses 41 kept paths in an 820 × 428 point window in both appearances. The baseline removes the rows and loses the offset during the pending read. The candidate retains the document and its original offset, then reports 40 matches and shows the first match with the original keeper label. Clearing a second pending query returns to 41 locations and keeps the retired result out of the list.

The fixture reports native layout and painted content at controlled states. It does not measure display presentation, VoiceOver speech, or foreground frame intervals.

[Before and after captures](../../dist/native/Comparisons/772-773/locations.html).

## Regression coverage

The focused run passed 82 XCTest and 28 Swift Testing cases, including app inspection and review, duplicate keeper labels, search, results, history, and review lifecycle. The complete serial Swift Testing run passed 365 cases. Both app bundles passed strict local signature verification, and the 773 helper passed seven packaged checks for bound storage, review, duplicates and recovery. [Verification record](../../dist/native/Comparisons/772-773/verification.json).
