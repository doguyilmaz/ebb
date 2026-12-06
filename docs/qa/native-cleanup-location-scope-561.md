# Review and protected locations in Clean up

Build **0.8.315 / 561** gives both groups of locations in a mixed finding a link from Overview. The **For review**, **Protected** and **All** scopes share the existing location list, search and sort. **Review this item…** prepares the whole finding, so the review identifies the exact proposed changes and the exact locations being kept.

| Before | After | Why |
| --- | --- | --- |
| The protection notice could open its locations, while the rest were mixed into All. | Review and protection counts sit side by side and open their corresponding rows. | Same-named files can be distinguished before opening a review. |
| An ignored finding could still lead with Delete permanently. | Overview shows that the item stays in place. Details retains the suggestion under **Suggested when included**. | The current effect and the earlier suggestion have distinct places. |
| A delayed successful finding review could appear after a newer scan. | The app checks the current scan again at receipt and discards the retired server review. | The displayed review stays tied to the scan behind the selection. |

## Verification

The 524-point mounted inspector checks the paired location counts, three scope controls, search and sort in light and dark. The tests reproduce the earlier ignored decision copy and missing scope link. The index check covers same-named paths, accented search terms and an unknown recorded protection reason. In the delayed-response regression, a held finding-only plan arrives after the app accepts a newer scan. The transport sees preparation and discard, and no review opens or enters the queue.

The foreground fixture used production desktop views and the signed helper against a saved scan of three owned files. The mixed finding contained one `Render.cache` under Local renders and a second under Approved masters. Each location scope displayed only its matching path. Opening review from **For review** still returned both exact paths from the service, with the local copy available for Trash and the protected copy blocked. Discard restored the local location list. The ignored scratch finding showed its current status in Overview and the earlier permanent suggestion only in Details. The 33-step foreground flow passed twice. The saved scan and all three payload hashes matched at teardown, and the review and operation queues were empty.

The full Swift run passed 970 XCTest and 306 Swift Testing cases, with seven opt-in XCTest skips. The 561 bundle passed strict signature verification. Its exact helper passed bound-source recovery and the native integration suite, including review, Trash and exact-byte Undo. The app, server and cleanup Go package tests passed. The recorded 560 desktop executable, helper and Info.plist hashes matched.
