# Keep the failed folder name readable in Browse

Build **0.8.503 /749** uses the file search area to show a failed folder name and its recovery actions. While an earlier folder remains displayed, the toolbar shows the requested folder, **Stay here** and **Retry**. Returning to the earlier folder restores its search field and query. The file table keeps its frame and selection through the transition.

## Compare 748 and 749

The 1050 × 680 point fixture simulates opening **Archive Studio** from a different folder. The previous build collapses the name to **A…io** because the disabled filter occupies 200 points. In 749 the name fits in live List, recorded List and Large files. The screenshots use the same mounted window and failure responses for each pair. [Open the three comparisons](../../dist/native/Comparisons/748-749/browse.html).

## Verification

All 49 focused XCTest cases passed. They cover normal navigation, pending and failed opens, and the selection and scroll geometry of the existing table. The failed-open replay checked the complete destination name, the separation of the two recovery actions in the rendered pixels, and that returning uses the verified earlier rows without a new read. The toolbar and full application performance are separate measurements. [Broad 748 suite and PDF recognition checks](native-duplicate-keeper-748.md#verification).

The prepared 749 app passed strict local signature verification. The bundled helper passed six bound-location checks and a native store replay covering PNG and PDF duplicate search, the exact keeper, Trash and byte-for-byte Undo. [Packaged folder check](../../dist/native/Comparisons/748-749/packaged-folder-check.json).
