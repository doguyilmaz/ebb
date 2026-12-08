# Exact copies on a mounted disk

Build **0.8.491 /737** gives the user two routes when the folder chooser is pointed at the root of a mounted disk. **Choose folder…** opens the folder chooser at that location. **Choose disk to scan…** opens the Storage location picker for explicit selection and confirmation. Once that disk has a saved scan, **Use disk scan** switches Exact copies to it. The failed folder search supplies no removal authority or repeat command.

To compare 736 and 737, mount an owned APFS image containing a `Media` folder and two identical files larger than 1 MiB. Open **Duplicates → Exact copies**, choose the mount itself and start the search. Then choose `Media` and start the independent search. For the whole-disk route, select the image in Storage, wait for the bound disk scan, return to **Exact copies** and select **Use disk scan**. Use a separate test profile for this run so both builds start with the same saved-scan state.

Swift duplicate image and PDF content reads disable automatic dataless-file materialization on the calling thread before opening the path. The synchronous scope restores the previous thread policy when it returns, including after a read throws. A failed policy check ends the read. The process policy and other threads keep their existing behavior. The same reader still uses the verified file stamp and descriptor chain. [Apple XNU policy implementation](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/kern/kern_resource.c).

## Verification

The strict local signature check passed. In the signed helper A/B test on the same 96 MiB APFS image, 736 returned `a mounted disk itself cannot be an app removal target`. Build 737 returned `folder-location-mounted-root` with both search routes. Independent `Media` search and Exact copies from the saved whole-disk scan each found the same one group. Independent search produced no saved disk scan. Duplicate search preserved the whole-disk record and both input files stayed byte-identical.

All 30 Go packages with tests passed. The focused run passed 47 XCTest cases and 23 Swift Testing cases. Its separate packaged-helper integration then passed using guarded PNG and PDF previews, keeper review, Trash and Undo in an owned fixture. Native layout checks at 1112 × 704 found both recovery controls on the same line without an outer scroll in light and dark. The preview test verified policy restoration after success and error and an unchanged process policy. These checks used local data and a disk image. Live File Provider accounts and physical removable disks remain open. [Native captures](../../dist/native/Comparisons/736-737/duplicates.html).

## Helper workload

`scripts/native-workload-benchmark.py` ran three alternating pairs after warmup against the signed helpers using 55,032 generated files. Matching trees and 16 duplicate groups were verified in every pair. The fixture covered full and incremental scans, duplicates, review, Trash and Undo.

| Median | 736 | 737 |
| --- | ---: | ---: |
| Full scan wall time | 113 ms | 94 ms |
| Full scan CPU | 0.15 s | 0.15 s |
| Full scan peak RSS | 27.6 MiB | 28.1 MiB |
| Exact copies wall time | 50 ms | 36 ms |
| Exact copies helper CPU | 56 ms | 50 ms |
| Exact copies helper RSS after search | 38.4 MiB | 38.5 MiB |
| Trash wall time | 23 ms | 30 ms |
| Single Undo wall time | 12 ms | 10 ms |

Wall times varied across all three pairs with overlapping ranges. The sample describes warm local helper behavior and cannot establish a speedup. Swift presentation, thumbnail I/O cost and launch frame pacing were outside this workload. [Raw measurements](native-duplicate-mounted-root-workload-737.json).
