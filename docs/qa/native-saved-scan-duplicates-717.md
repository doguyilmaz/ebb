# Recorded scan duplicate search in build 717

Build **0.8.471 /717** collects eligible files in one pass over the recorded tree. It uses the stored size, flags and modification time to filter candidates. It constructs paths for same-sized groups and the selected reference when needed. Directory exclusions, size thresholds, shared file rules, bound reads, content digests and the existing review proof all use the same policies. The tree traversal checks cancellation every 256 entries and before returning, including inside a single large folder.

## Candidate collection

Seven alternating measured pairs followed one warmup per executable on an Apple M2 Pro with 32 GiB RAM, macOS 26.7.1 (25G241), AC power and no recorded thermal warning. The Go 1.26.11 fixture stores 250,000 files below the selected threshold and two equal-sized matches. The fixture reader returns the same in-memory digest for the two candidates. Each iteration asserts that the match still contains exactly two files.

| Recorded tree | Median time 716 → 717 | Range 716 → 717 | Go bytes allocated per call 716 → 717 |
| --- | ---: | ---: | ---: |
| One wide directory | 8.02 → 0.96 ms | 7.99–8.29 → 0.96–1.13 ms | 9,231,716 → 2,818 |
| 50,000 directories | 13.22 → 2.92 ms | 13.13–13.32 → 2.88–3.22 ms | 9,487,241 → 802,771 |

## Packaged scan, search and file operations

Five alternating pairs per layout followed one warmup per helper. Each fresh CLI process scanned and saved 55,032 generated files on local APFS with warm OS caches. A fresh bundled server read that saved scan, refreshed it, found the same 16 exact-copy groups, generated their review, moved the 16 approved copies to its fixture Trash and put them back. The probe compared both builds' complete normalized saved-node fingerprints, verified each copy's SHA-256 and live file stamp, checked every review and Trash path, then compared restored bytes. The matching saved-node fingerprints include the unmodified refresh results.

| Median by layout | 279 directories | 5,779 directories | 55,279 directories |
| --- | ---: | ---: | ---: |
| Full scan and save, ms | 85.84 → 87.42 | 172.99 → 167.34 | 965.41 → 986.44 |
| Full scan process CPU, s | 0.15 → 0.15 | 0.52 → 0.51 | 3.88 → 3.97 |
| Full scan peak RSS, MiB | 27.14 → 26.91 | 30.67 → 31.22 | 44.13 → 44.56 |
| Full scan peak physical footprint, MiB | 12.05 → 11.72 | 15.53 → 16.05 | 28.78 → 28.94 |
| Exact duplicates inside the engine, ms | 13.49 → 13.34 | 13.23 → 12.53 | 16.47 → 10.33 |
| Exact duplicates through the API, ms | 21.05 → 20.83 | 20.44 → 21.36 | 23.22 → 21.11 |
| Helper CPU during exact duplicates, ms | 57.29 → 57.38 | 56.30 → 53.23 | 50.83 → 46.30 |

The exact-copy engine finished sooner for 717 in every 55,279-directory pair. The paired difference ranged from −6.83 to −3.18 ms. API wall time for that layout includes status polling at 5 ms intervals and had a wider paired range of −12.40 to +0.43 ms. Full-scan timing varied by layout.

The probe records separate helper CPU, RSS, physical footprint, lifetime peak footprint, attributed disk bytes and interrupt wakeups around each operation. Memory endpoints describe occupancy before and after a stage. The lifetime peak includes preceding operations. All full-scan samples recorded zero block I/O operations under the warm-cache conditions. In the many-directory fixture the exact search wrote a median 20 KiB and the Trash call wrote a median 432 KiB in both builds. The prepared package size was about 53.8 MiB on disk for each build.

The first deep-layout Trash call was later on 717 in all five pairs. Its paired median was +3.08 ms (+0.20 to +11.75 ms). The opposite starting order narrowed the paired median to +2.10 ms (−2.03 to +2.69 ms). All receipts, restored bytes and file targets passed both series. The observed delay remains small and mixed across pairs after reversing order. A stable Trash timing regression remains unproven.

## Desktop startup and idle

Three alternating launch pairs followed one warmup per app. Isolated copies opened the same 16,800-file saved scan with two history snapshots. Measurements came from in-process startup markers and macOS process counters. Snapshot and fixture fingerprints matched after the run, and every owned helper exited. The two warmup workspace measurements were 488.1 and 1,355.2 ms for 716 and 717 respectively. The raw record retains both warmups outside the three-pair medians.

| Measurement | Build 716 | Build 717 |
| --- | ---: | ---: |
| Workspace mounted, median and range | 476.9 ms (434.7–477.1) | 383.3 ms (365.6–471.5) |
| Folder map mounted, median and range | 601.3 ms (553.6–608.0) | 509.3 ms (479.7–588.7) |
| Desktop CPU over five idle seconds | 16.94 ms | 12.89 ms |
| Desktop settled RSS / physical footprint | 117.84 / 41.64 MiB | 117.89 / 42.39 MiB |
| Helper CPU over five idle seconds | 1.59 ms | 0.76 ms |
| Helper settled RSS / physical footprint | 25.12 / 11.02 MiB | 24.86 / 10.80 MiB |

The median desktop lifetime peak physical footprint was 74.42 MiB on 716 and 74.75 MiB on 717. The five-second observations recorded zero attributed disk bytes and zero package-idle wakeups. The desktop recorded a median 4 and 5 interrupt wakeups, and the helper 33 and 23. These short observations describe this saved-scan workload and leave first-install launch, minimized or closed idle, foreground presentation and longer lifetime behavior open. [Raw paired observations](native-saved-scan-duplicates-717.json).

## Verification and reproduction

The 30 Go test packages, race checks for tree, duplicates, app and server, strict package signature checks and six signed bound-scan and duplicate controls passed. A wide-directory test cancels during enumeration and confirms that the traversal stops at its next check. The signed controls verify that a substituted scan root is refused while the previous result and both fixture trees survive. The resource counter shared by both scripts was also checked by running the quiet, edited and reopened selected-folder probe on 717.

In [the comparison catalog](native-comparison-catalog.md), open builds 716 and 717 separately and run **Duplicates → Exact copies** on the same recorded data. Use `scripts/native-workload-benchmark.py` to repeat the signed workload with the two `Contents/Helpers/ebb` executables. Give it a fresh output JSON path, a layout and at least three repetitions. Cold OS caches, provider-specific behavior, live user cancellation latency, energy and foreground presentation remain open.
