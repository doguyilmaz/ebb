# Browse file table updates

Build **0.8.347 / 593** keeps the native table and its column controls in place when refreshed inputs describe the same files. Row highlighting is restored after reordering or replacing the data. Cleanup checkboxes and Finder availability update on the retained rows when the selection or mount policy changes.

The header retains the accessibility elements for its columns while their positions, sort values and availability change. Hiding the file-count column still falls back to size sorting. Closing the table detaches the column controls. A new base location refreshes existing row captions even when the table key and file data are unchanged.

## Measurement

The mounted AppKit fixture uses 5,000 files and an active keyboard highlight. It measures the median of seven 100-update batches using the same items and context. The debug build's median was 2,904 µs per update before the change, 23 µs in the first fixed run and 24 µs in the broader verification run. The original column element was replaced by an unchanged update before the change. It keeps its identity in the fixed fixture. This experiment measures steady updates in an existing table on this Mac. Directory loading, scrolling frame timing and VoiceOver speech have separate acceptance scope.

## Verification

- 93 targeted XCTest cases and 15 targeted Swift Testing cases passed across Browse, the native table, charts and related views. The complete Swift Testing run passed all 317 cases in 64 suites. The full XCTest suite was last run on build 592.
- The prepared 0.8.347 build 593 bundle passed strict recursive signature verification. The packaged helper passed the bound scan smoke checks for saved identity, rescan, refusal of a replacement root and recovery after explicit reselection.
- The desktop executable, bundled helper and Info.plist in the build 592 comparison package matched their recorded SHA-256 hashes.
