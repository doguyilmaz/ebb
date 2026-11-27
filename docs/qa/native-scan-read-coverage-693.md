# Scan coverage and unread folders

Build **0.8.447 /693** shows **Limited coverage** in Storage and explains the missed read in Scan details. Read errors and observed online-only items have separate counts and explanations. A full scan records the read failures it encountered. A journal-only check keeps that evidence. A check that reads only changed folders can report its own failures and retains the presence of earlier gaps. A successful full scan clears resolved read issues.

Folder review keeps a directory marked unread or containing an unread directory, alongside the existing mount and sync boundaries. The full snapshot can represent incomplete directories without treating them as complete folder-removal evidence. The review still considers separately observed files. The display uses the earlier scan's saved problem count when an older full-scan record lacks the new coverage field.

## Verification

The same three-file arrangement ran under two separately owned, descriptor-bound APFS fixtures. One nested directory had no read permission. Build 692 recorded the read error and proposed its parent. Build 693 reported two visible files and one read issue and kept that parent. After read permission returned, build 693 found all three files, cleared the warning and could review the parent again. We discarded the plans without approval. The operation history stayed empty and all fixture file hashes matched.

The 693 helper also scanned an owned, separately mounted APFS image with the same permission failure. Detaching it made the saved selection unavailable and preserved both saved scan files byte for byte. Reattaching the same image restored its identity. After access returned, another full scan cleared the warning and returned all three files. The image was detached at the end.

Opening the 693 package in an isolated application profile showed the coverage badge in Storage and the error count, explanation and action in Scan details. The recovery scan updated the open popover to Full scan complete. The shell Accessibility probe verified the live labels and action after the desktop capture tool could not find the window. Hosted AppKit layout tests verified the matching labels and action bounds at the actual popover width in light and dark, including a scan with both an online-only folder and a read error.

The 693 helper read the 692 snapshot and surfaced its saved read error. The old metadata and tree hashes were identical before and after. All 30 Go packages and race tests across six affected packages passed. The full native run recorded 1,102 XCTest cases with zero failures and seven opt-in cases skipped, and 346 Swift Testing cases passed. The generated client types and web typecheck passed. The published bundle passed strict, deep signature verification and the five bound-scan smoke checks.

The fixture supplied a real local permission failure. Online-only flags were exercised by controlled walker and native-layout tests. Live accounts, physical media and network/provider disconnection remain open.

After the isolated app, helper and test processes exited, identity and open-file checks allowed removal of 1.90 GiB of temporary files. The comparison catalog retains both signed builds and their evidence.

## Resources

Five paired runs measured the signed 692 and 693 helpers on a warm local filesystem with 55,032 generated files. Each run matched the 279 directories, 98,385,920 allocated bytes and 16 duplicate groups. The benchmark checked the exact reviewed paths, Trash receipts and the restored bytes. The table shows medians.

| Metric | 692 | 693 |
| --- | ---: | ---: |
| Full scan elapsed | 85.09 ms | 86.22 ms |
| Directory walk | 34.60 ms | 34.60 ms |
| Full scan CPU | 150 ms | 150 ms |
| Peak RSS | 26.95 MiB | 27.25 MiB |
| Peak physical footprint | 12.05 MiB | 12.14 MiB |
| Refresh with unchanged fixture files | 197.70 ms | 194.36 ms |
| Exact Duplicates | 21.25 ms | 22.03 ms |
| Review | 2.94 ms | 3.13 ms |
| Trash | 21.79 ms | 19.62 ms |
| Restore one file | 9.44 ms | 9.49 ms |

Full-scan elapsed samples overlapped at 83.83–88.84 ms for 692 and 82.29–87.21 ms for 693. Each full scan recorded zero block read and write operations under the warm-cache workload. These results cover ordinary local filesystem work. Desktop frame pacing and provider I/O remain separate measures.
