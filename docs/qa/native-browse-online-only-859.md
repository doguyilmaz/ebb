# Online-only items in Browse

Build **0.8.613 / 859** shows **Kept · Online only** when the macOS metadata for a Browse List row reports a placeholder. This applies to rows carried over from a saved scan and to placeholders found during the live directory read. An ordinary empty local file keeps its normal size and actions.

An online-only row has no local size or item count in the table. Its action opens metadata in the same workspace. The detail shows the reason the item stays and offers to copy the exact location. Finder, folder navigation and cleanup are unavailable from that row. Escape returns to the same table, selection and window geometry.

The helper enumerates directory metadata with automatic materialization disabled. Ordinary cleanup checks a target again at review, approval and before each item. A separate check on the already-open parent uses the leaf's native flag before mutation. Existing folder and sync-boundary checks also apply.

## Verification

- 38 focused Swift tests passed. A mounted keyboard replay opened the online-only folder's details without an additional explanation or age request, then restored focus, the selected row and an unrelated cleanup draft. The 560-point light and dark layouts show the status, location copy and unavailable size. An isolated pasteboard verified the exact Unicode path.
- All 30 Go test packages passed. The tests cover an empty local file, native flag interpretation, new and previously recorded placeholders, filtering, kept-byte estimates and the review conflict response. Focused race checks passed in the app, walk, clean and server packages.
- The clean Swift test build took 111.2 seconds. Rebuilding the two changed test files against its cache took 12.2 seconds. Running the final tests with the compiled bundle took 15.8 seconds including the runner and 13.7 seconds inside XCTest. These stages ran alongside some Go checks.
- Preparing the local comparison bundle took 190.8 seconds, including 180.5 seconds building the Swift release. Strict local signature verification and seven packaged-helper checks passed. The seven checks took 1.5 seconds.
- The isolated signed app opened a saved fixture in a measured launch after one warm-up. Workspace mounting was observed at 312 ms and the map at 422 ms. The probe verified fixture fingerprints and helper exit. This is a startup smoke observation with warm OS caches.

## Local directory measurements

Four serial alternating pairs ran on an Apple M2 Pro with fourteen timed reads per case and warm APFS metadata. The baseline restores the previous directory method through a Go overlay. Sizes below are Go allocations per request. The fixtures contain local files.

| First 120 results | Baseline median | Changed median | Median allocation before → after |
| --- | ---: | ---: | ---: |
| 12,000 stored folders and 1,200 small files | 16.59 ms | 16.51 ms | 4,943,430 → 4,943,758 B |
| 3,500 stored folders and 7,000 small files | 16.45 ms | 17.00 ms | 2,646,520 → 2,652,696 B |
| 12,000 small files | 21.97 ms | 24.50 ms | 1,758,914 → 1,759,236 B |

The small-file-only ranges overlap (21.39–25.75 ms baseline, 20.05–29.96 ms changed). A repeat with the signed 858 and 859 helpers used four alternating pairs and twelve HTTP reads per run against the same 12,000 generated local files and saved scan. All results, fixture contents and saved scan fingerprints matched. Every helper shut down.

| Signed helper, 12,000 files | Build 858 | Build 859 |
| --- | ---: | ---: |
| Median request time | 21.90 ms | 22.37 ms |
| Median helper CPU per request | 22.32 ms | 22.93 ms |
| Median process lifetime peak footprint | 9.45 MiB | 9.31 MiB |

These measurements describe warm local Browse reads. Cold scans, whole-app resource use and frame pacing remain separate.

The online-only flags in the targeted checks were controlled fixtures. An owned APFS probe did not retain the flag when set through `chflags`. Real iCloud and third-party File Provider transitions, including refresh after download and verification of zero provider downloads, remain open.

[Signed helper samples](../../dist/native/Comparisons/858-859/signed-directory.json) · [Go benchmark samples](../../dist/native/Comparisons/858-859/directory-benchmark.log) · [Signed launch](../../dist/native/Comparisons/858-859/launch.json)
