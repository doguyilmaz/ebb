# Online-only folders in bounded Browse results

Build 0.8.679 (925) uses the observed online-only state before choosing the largest local items for Browse. Previously, a saved 2 MiB folder that had since been evicted displaced the only local file in a one-row page. Sorting in the desktop table could not recover the missing file. Available historical size and online-only metadata remain visible when space permits. The metadata check uses the existing live listing.

The regression failed on the earlier implementation. The tests exercise both enumeration orders, four page limits and a zero-byte local file. All 30 Go packages with tests passed, as did the focused race suite. The packaged helper passed bound location, duplicate and review checks. The 925 bundle passed strict signature verification.

## Directory benchmark

Two eight-operation runs per build in A–B–B–A order on the same Mac. Values are the mean of the two run averages, rounded. The query returns the top 120 entries.

| Fixture | Bytes allocated per query, 924 → 925 | Allocations per query, 924 → 925 | Wall time, 924 → 925 |
| --- | ---: | ---: | ---: |
| Saved folders and live files | 3,901,753 → 1,840,878 | 37,924 → 25,923 | 17.77 → 16.96 ms |
| Mixed directory | 1,457,083 → 879,702 | 18,418 → 14,917 | 18.02 → 17.07 ms |
| Live files | 602,632 → 602,608 | 12,956 → 12,955 | 24.07 → 23.27 ms |

The largest allocation improvement was in the saved-folder listing. Wall-time samples overlap in some workloads. These measurements cover one helper operation. Desktop frame pacing, sustained RSS and cold filesystem caches need separate measurements.

## Volume identity

The signed helper ran with a temporary home and two disposable APFS images. After ejecting the original, the previous selection was rejected. A scan request returned HTTP 202 and then finished with `scan-location-changed`, preserving the saved result. A read-only replacement at the identical mount path also rejected the original approval (HTTP 409). Explicit selection of the new volume succeeded and its review marked the file as blocked. SHA-256 verified both fixture files unchanged.

```sh
python3 scripts/native-bound-scan-smoke.py dist/native/Prepared/0.8.679-925/ebb.app/Contents/Helpers/ebb --check-volumes --check-review --check-duplicates
```

Separately, the host catalogue reported a permission-limited File Provider location covered by the cleanup guard. Provider identity and sync state could not be verified. No provider documents were opened. Live sync/offline transitions and physical drive disconnects remain open.
