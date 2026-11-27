# Show the scope of a Cleanup review

Build **0.8.475 /721** names the two selection sources where they meet. On Clean up, the pane reviews the checked cleanup items, including any checks outside the active filter. When Browse also has checked paths, the status bar shows the counts from both sources and offers **Review all … selected…**. The pane then labels its own action **Review … cleanup items…**. With only cleanup items checked, one action remains in the pane. With only Browse paths checked, the status bar names those items.

An individual finding still opens its own review. Clearing the cleanup selection leaves Browse paths checked. A combined review waits for current cleanup findings. Its action checks the captured request and connection again before preparing the review.

## Compare 720 and 721

Check two files or folders in Browse, then check two cleanup items. Use a filter that hides one checked cleanup item. Open the two builds separately from the [local comparison catalog](native-comparison-catalog.md). Verify that the footer names the two cleanup items and identifies the hidden check, while the status bar names both sources and the four selections. Clear either selection and verify that the other stays available. [Light and dark captures](../../dist/native/Comparisons/720-721/cleanup.html).

## Verification

The mounted comparison used the shipping views at 1200 × 740 and 1380 × 900 points, each in light and dark appearance. On the 720 source, all four combinations showed the duplicate review when only cleanup items were checked and missed the explicit scopes in the mixed state. On 721, the mixed scope and both controls render within their regions, and the native outline instance and viewport stay fixed. The 65 focused XCTest and 41 Swift Testing cases passed.

The full serial run finished 1,130 XCTest cases with seven environment-gated skips and zero failures, and passed 355 Swift Testing cases. The separately recorded Storage file-detail AttributeGraph warnings recurred in that test. [Earlier Storage verification](native-storage-file-detail-680.md).

The same isolated APFS scenario ran against the packaged helpers from both builds. A cleanup-only request prepared exactly two findings and was discarded. The mixed request prepared two findings and two Browse files. Executing it without approval was refused. After approval, four fixture targets moved to Trash and were restored with their original SHA-256 values. An unselected file sharing the two Browse files' name retained its bytes throughout. The 721 package passed strict signature verification and all six selected-location and duplicate controls.

In a separate run, the 721 desktop opened against a generated sandbox. Native Accessibility actions checked two folders in Browse and two findings in Clean up, opened each review and discarded it from the sheet. The helper reported exactly the two finding paths in the first review and both folder paths plus both findings in the combined review. Clearing Clean up left both Browse checks available. The run recorded zero cleanup operations and all five fixture files retained their SHA-256 values.

Physical pointer timing, spoken VoiceOver and display frame pacing remain open.
