# Identify the selected keeper in duplicate review

Build **0.8.502 /748** shows the exact file associated with each proposed Trash item. The review's **Stay in place** scope labels the selected keeper and the copies whose checkboxes were cleared. The details of a Trash item give both its own path and the corresponding keeper's path.

Both duplicate planners derive the relationship from the private proof for the item. A native review for explicitly selected copies is discarded if a returned relationship contradicts the selected keeper. Older plans can still show their retained locations without a recorded role. Approval and execution continue to rely on the helper's private file checks.

## Compare 747 and 748

Find three identical files in **Duplicates → Exact copies**. Choose one as the keeper, uncheck the second and review the third. Check **Stay in place**, then return to the proposed item and open **Details**. The captures use the same filename in three directories, with **Originals** as keeper, **Archive** unchecked and **Inbox** proposed for Trash. [Open the light and dark comparison](../../dist/native/Comparisons/747-748/review.html).

## Verification

The added render test reproduced the missing keeper path in both appearances on the previous source. The final focused selection passed 62 XCTest cases. The tests check same-named files, the exact path in Details, the distinction between keeper and unchecked copy, partial and legacy metadata, and the native client's refusal of a contradictory response. The complete Go suite passed. Race checks passed for application state, cleanup and server, including both duplicate plan routes.

The signed helpers prepared the same saved-scan review for three byte-identical fixtures. Build 748 also recorded the original as the Inbox item's keeper, and reopening the plan retained the relationship. SHA-256 checks confirmed the files stayed intact. The packaged 748 helper passed six bound-scan checks and a separate native store replay. That replay searched a selected folder, read its PNG and PDF previews, moved only the requested extras to fixture Trash and restored them byte for byte. [Packaged replay evidence](../../dist/native/Comparisons/747-748/packaged-checks.json).

The broad XCTest run exposed a Browse toolbar layout issue. A failed open shows **Couldn’t open A…io** for **Archive Studio** at 1050 points. **Stay here** and **Retry** remain visible. The same name check failed in an isolated rerun for live, recorded and Large files lists. [Mounted failure capture](../../dist/native/Comparisons/747-748/browse-failure-title.png).

The broad run exercised 1,172 XCTest cases with seven optional skips and eight failed assertions across three cases. All 356 Swift Testing cases passed. Three XCTest assertions are the Browse failure above. Five are text recognition assertions in PDF comparison. The 852-point capture shows all twelve page numbers, including 1 and 7. The recheck's page readout also passed its independent pixel equality assertion. [PDF strip capture](../../dist/native/Comparisons/747-748/pdf-page-strip.png).
