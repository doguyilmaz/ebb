# Locate the compared copy and keep large comparisons readable

Build **0.8.568 / 814** adds **Locate** when the compared copy is outside the active copy list. It selects and scrolls to the exact copy in **All copies**. Both comparison panels and the cleanup draft retain their current state. The same action is available in the copies list of an enlarged preview.

At 952 points the 2,000-copy toolbar uses one row with complete scope labels and a compact count. At 852 points, the scope and navigation controls have separate rows with a fixed allocation for that width. The heading shows the copy count and the review action has space for its own count. Accessibility keeps the full match, review and navigation labels. OCR bounds in the mounted regressions verify the rendered labels in both appearances.

## Source measurements

The active comparison reuses one match index. It calculates estimated savings again when the match, keeper or exclusions change. The filtered AppKit list maps each path to its displayed row when rebuilding the list. Earlier result callbacks retain the existing revision guard.

Seven alternating optimized pairs followed one warmup per build. The probe compiles the corresponding production `DuplicateChoices` sources and the shared release EbbCore. Preview and result-projection owners are idle stubs in this probe. Each loop verifies the exact ordered pair, old and new row offsets, exclusion, and estimated bytes for 320 alternating steps near the end of the match.

| Copies | First selection, 812 → 814 | 320 comparison steps, 812 → 814 |
| ---: | ---: | ---: |
| 4 | 0.86 → 0.81 ms | 3.34 → 3.16 ms |
| 1,024 | 0.85 → 1.50 ms | 377.42 → 3.53 ms |
| 12,000 | 9.86 → 16.47 ms | 4,489.83 → 3.80 ms |

The larger matches pay for the index on first selection. The probe measures source-level comparison work without rasterization, SwiftUI layout, physical display frames or disk I/O. It does not establish a whole-app memory or interaction budget.

[Screens and measurements](../../dist/native/Comparisons/812-814/comparison.html) · [Paired raw timings](../../dist/native/Comparisons/812-814/comparison-timing.json)

## Signed verification

The foreground comparison used builds 812 and 814 with four identical generated photos. It opened the keeper and comparison previews, advanced to another copy, opened its preview and left it out of review. In **In review**, build 814 located the still-previewed file in **All copies**, selected its row and kept its review checkbox clear. The window bounds and the fixture fingerprints matched. Both helpers exited and retired their server records.

The signed 814 helper passed seven bound-scan, file-detail, duplicate-search and review checks. The independently enabled native-store replay also passed local folder search, guarded PNG/PDF previews, exact-keeper review and byte-for-byte Trash/Undo using disposable files. Each .app passed strict local signature verification.

The full Swift run reported 1,243 XCTest cases with eight conditional skips and zero failures. All 373 Swift Testing cases passed.

[812 foreground control](../../dist/native/Comparisons/812-814/foreground-812.json) · [814 foreground](../../dist/native/Comparisons/812-814/foreground-814.json) · [Store](../../dist/native/Comparisons/812-814/store-814.json) · [Helper](../../dist/native/Comparisons/812-814/helper-814.txt) · [Swift results](../../dist/native/Comparisons/812-814/swift-verification.txt)
