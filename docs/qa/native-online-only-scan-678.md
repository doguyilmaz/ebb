# Show which online-only items a scan observed

Build **0.8.432 / 678** marks a scan with observed online-only items in the workspace header. Scan details gives the separate file and folder counts and explains the scope of local disk totals. The scanner counts a file’s observed metadata, charges zero local allocation for its online-only contents, and leaves an online-only folder unopened. Each count covers entries observed during that scan. The contents of an unopened folder are unknown.

The saved scan and history store use optional metadata. A journal-only check can carry the observation forward when it leaves the inventory unchanged. A partial re-enumeration clears it because the walker only checked part of the inventory. The counts provide scan context. Bound scan admission and cleanup continue to use filesystem evidence.

## Verification

The full Go run passed all 30 packages with the system temporary location. Focused race tests passed for the walker, history store and app publication. Tests distinguish a locally allocated file, a metadata-only file, a skipped online-only folder and a skipped mount. They verify that local allocation, directory traversal, persisted counts and the journal-only versus relisted cases agree. The generated API types and the web client typecheck pass.

The first Go run used the QA directory under `/private/tmp` as `TMPDIR` and hit legacy path-alias failures. An overlay of the 677 source reproduced two of the failures, including the legacy cleanup-scope check and the saved incremental-tree path check. The final Go and race runs use macOS’s default temporary location. The legacy alias case remains open.

All 17 focused XCTest cases and 22 Swift Testing cases passed. The mounted native test verifies the counts, local-coverage explanation and change-check action at the actual popover width in light and dark. The exact 678 helper passed five bound-scan checks. The prepared app passed strict, deep signature verification. The preceding desktop executable, helper and Info.plist matched their saved hashes.

The foreground replay opened a generated 40-file local scan from the signed package. The saved metadata supplied 12 online-only files and one online-only folder as controlled input. The header indicated online-only items and the opened popover showed both counts, the local-allocation explanation and Check for changes. The 40 data files and both saved scan files matched their original hashes. Live provider transitions remain open.

## Resource measurements

Three paired trials used the signed 677 and 678 helpers, a warm local filesystem and 55,032 generated files in 279 directories. Both reported 98,385,920 allocated bytes and the same 16 duplicate groups. Each trial verified the reviewed paths, individual Trash receipts and restored bytes. The table shows the median of each set of three.

| Measurement | 677 | 678 |
| --- | ---: | ---: |
| Full scan elapsed | 103.65 ms | 108.38 ms |
| Full scan CPU | 190 ms | 210 ms |
| Peak RSS | 27.16 MiB | 27.27 MiB |
| Peak physical footprint | 12.17 MiB | 12.19 MiB |
| Refresh with unchanged fixture bytes | 182.86 ms | 197.21 ms |
| Exact duplicates | 23.58 ms | 24.42 ms |
| Review | 3.75 ms | 4.24 ms |
| Move reviewed copies to Trash | 25.24 ms | 24.14 ms |
| Restore one copy | 10.51 ms | 10.24 ms |

Full-scan elapsed time ranged from 95.78 to 103.97 ms on 677 and from 107.66 to 232.52 ms on 678. The slowest 678 run also had a 389.18 ms refresh. The host and warm cache were uncontrolled. The sample is too small to attribute timing differences to the counting change. Each full-scan process recorded zero block inputs and outputs. The refresh ran incrementally but relisted 15 folders in all six trials. This workload used locally available files, so it measures the ordinary scan path.

The foreground fixture and its helper exited before cleanup. Identity and open-file checks allowed removal of 2.38 GiB of temporary build and test files. Prepared builds 677 and 678 remain available for comparison.
