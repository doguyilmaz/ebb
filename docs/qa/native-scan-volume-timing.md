# Scan completion and volume metadata timing

Prepared **0.8.184 /430** from `7b99a86`. The APFS layout read now overlaps the independent snapshot, capacity and access queries. The scan joins the APFS work before using its result. Each failed metadata query still falls back independently, including the statfs-only path. The folder reader, worker defaults and root identity checks retain their earlier behavior.

## Measurements

Apple M2 Pro, 10 logical CPUs, macOS 26.7.1, local APFS. A temporary Go test exercised `App.Scan` with the default workers, a captured root identity and a fresh full walk for each sample. The app home and scanned files were generated and isolated. Only the exact read-only `diskutil apfs list -plist` and `tmutil listlocalsnapshots /` calls were allowed in the real-metadata runs. Their output stayed inside the process. The control blocked both commands. An untimed pair of scans preceded each block. Serial and parallel binaries alternated across four blocks of six timed samples per variant and fixture. Wall timing ended after the result was published.

| Fixture | Total medians, serial → parallel | After the walk, serial → parallel | Total p95, serial → parallel |
| --- | ---: | ---: | ---: |
| 54,841 file entries in 9,124 directories, real metadata | 609.4 → 577.5 ms | 469.5 → 409.1 ms | 834.5 → 764.1 ms |
| 24,004 files in 5 directories, real metadata | 489.1 → 421.8 ms | 470.0 → 403.5 ms | 613.1 → 478.9 ms |
| 54,841 file entries, blocked external queries | 136.6 → 138.4 ms | 24.2 → 24.2 ms | 147.7 → 165.3 ms |

The deep fixture uses 120 projects with 75 child folders each and a mixture of empty and written files, sparse files, hard links and directory symlinks. The wide fixture has four directories with 6,000 empty files and one allocated 2 MiB file each. File and directory counts, allocated and unique bytes, logical sizes, a digest of the directory paths and metadata, findings, and the number of snapshots matched within each comparison. The walker stage was within 0.3 ms on the two real-metadata runs. The blocked-query control showed no clear total gain. The p95 values are coarse with 24 samples and include normal host variation.

Earlier screening put most sampled walker time in the macOS directory open and bulk-read calls. Worker counts above eight brought little benefit on the deep fixture. Replacing the open bridge and closing leaf descriptors earlier produced small, inconsistent shifts across the deep and wide trees. Those experiments stayed out of production. Cold caches, other volumes and providers, the native startup window and frame pacing remain separate validation work.

## Validation

The regression test holds the APFS query while checking that the snapshot query starts. The serial implementation failed at that barrier. The current implementation publishes the fallback capacity and snapshot data even when the APFS query fails.

All 30 Go packages passed. The volume, app and server suites also passed with the race detector.

The packaged helper passed bound scan and rescan with a home-relative finding and rejected a replaced root without modifying the saved result or either fixture tree. The packaged incremental age check matched a full scan across all three checked directories. Strict signature and version checks passed. All 780 fingerprints across the prior 156 comparison apps matched. Cleaning this checkpoint's generated fixtures, profiles and build scratch released 518,823,936 allocated bytes.
