# Keep the app removal decision visible while reviewing protected locations

Build **0.8.472 /718** gives the removal sheet two views, **Review items** and **Outside this review**. Each shows its count. The app identity, app outcome, partial-check warning, planned item size and footer stay in the same place while the list changes. The two lists retain their own search. The planned-items list stays mounted and preserves its current scroll position. The protected list mounts when first opened.

The outside view keeps the recorded distinction between protected, unchecked and other locations. It retains each reason, the exact path, access to Copy location and the stored app or service evidence. The acknowledgement and file action are disabled there. **⌘2** opens outside locations and **Esc** returns to the proposed items. The engine continues to enforce the original plan's scope and eligibility.

## Compare builds 717 and 718

Open the same app removal review in both prepared builds through [the comparison catalog](native-comparison-catalog.md). Use a review with a protected or unchecked location. Check the proposed items, read a kept location's reason, then return. In 718, the title and action bar should remain in place and Return should leave the review untouched while outside locations are visible.

The paired light and dark captures use the same 820 × 474 pt partial review with a long application name. The 820 × 640 pt captures show the filtered outside view using a separate multi-item review. [Open the captures](../../dist/native/Comparisons/717-718/review.html).

## Verification

The mounted AppKit replay verifies both appearances with the real keyboard equivalents and an isolated transport. It keeps the title, app decision and footer action at the same coordinates, shows kept and unchecked locations, and registers no approval or execution when Return is used in the outside view. Esc restores the planned list and its search and scroll position. Reopening the other list restores its query. After returning, the same Return command reaches the fixture's approval and execution handlers. The fixture handler changes no files.

The 47 focused XCTest cases passed, along with all 30 Go packages and strict bundle signature verification. The packaged helper passed 17 app inspection, review, reset, removal, Undo and configuration-reference checks plus six selected-location and duplicate controls. A separate native-store replay used the packaged helper to verify app observation, the initial empty selection, exact data-only Trash and byte-for-byte Undo in an isolated home. Foreground pointer and VoiceOver acceptance, physical frame timing and long-run resource measurements remain open.

The full XCTest run completed 1,127 cases with seven environment-gated skips and zero failures. The first Swift Testing run recorded three connection timeouts in `ScanCompletionEventStormTests`. All three passed in isolation. The complete serial Swift Testing rerun passed 355 tests in 65 suites. The full run also re-emitted the previously recorded mounted Storage file-detail SwiftUI diagnostics. [Earlier Storage verification](native-storage-file-detail-680.md).
