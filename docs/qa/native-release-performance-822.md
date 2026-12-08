# ebb 822 release performance baseline

The locally signed 0.8.576 / 822 bundle measured 56.38 MiB on disk. The app and helper ran in disposable profiles on Mac14,9, macOS 26.7.1, on AC power with no reported thermal warning. Process launches and scans used warm OS caches. Each launch or helper comparison used the same generated data across builds. The raw results keep all samples, including warmups.

## Opening and loading the saved workspace

Three measured pairs after a warmup per build used empty profiles and a 16,800-file APFS scan with two saved snapshots. WindowServer bounds were polled. Accessibility was left out of this run, and the workspace and map milestones came from SwiftUI's in-process `onAppear` markers.

| Milestone | 821 median (range) | 822 median (range) |
| --- | ---: | ---: |
| Empty, first window observed | 209.5 (197.8–219.7) ms | 223.0 (215.0–236.8) ms |
| Empty, workspace mounted | 286.5 (274.5–298.8) ms | 306.1 (290.5–312.5) ms |
| Saved scan, first window observed | 214.3 (209.5–218.7) ms | 207.3 (203.8–212.6) ms |
| Saved scan, workspace mounted | 314.2 (308.4–323.2) ms | 312.9 (294.4–315.5) ms |
| Saved scan, folder map mounted | 430.6 (416.9–435.7) ms | 425.6 (399.7–427.1) ms |

The empty workspace took 4.0, 7.4 and 37.9 ms longer across the three pairs. On the saved scan, the 822 process took 163–179 ms from app initialization to loading-view mount, and 157–167 ms from connection readiness to map mount. The latter span remained similar on the sample where the read started early and its receipt took longer. Map publication itself took 0.20–0.24 ms. The helper connected in 24–31 ms on those saved-scan samples.

Instruments App Launch reached its recording limit but did not finish exporting within 45 seconds. The fallback `sample` run also failed to finish within its timeout. Both isolated processes were stopped. The startup phase timings are valid, but the main-thread call stacks within those intervals remain unverified.

After settling, the three-second saved-scan windows recorded median physical footprints of 38.70 MiB for the desktop and 11.27 MiB for the helper. Median sampled RSS was 114.69 and 25.55 MiB. The desktop used 0.07 ms median CPU and the helper median rounded to 0.00 ms. Neither was attributed disk I/O during these short idle samples. All owned helpers exited after quit. The input files and saved snapshots retained their fingerprints. Opening the empty profiles created no scan.

## Full scan and reviewed operations

Each layout contains the same 55,032 files. A warmup and three alternating pairs ran the 821 and 822 packaged helpers. The script checked equal saved nodes, file and directory counts, duplicate groups, and fingerprints and identity after Trash and Undo. The scan timings include the CLI process and snapshot publication. Subsequent actions use the scoped helper API and have separate process counters.

| Layout | Directories | Full scan 821 → 822 | 822 scan CPU / peak physical footprint | 822 files/s |
| --- | ---: | ---: | ---: | ---: |
| Ordinary files | 279 | 89.1 → 89.9 ms | 0.16 s / 12.02 MiB | 611,930 |
| Deep branches | 5,779 | 190.5 → 192.8 ms | 0.63 s / 14.19 MiB | 285,381 |
| One file per branch | 55,279 | 1,253.8 → 1,209.3 ms | 4.92 s / 23.99 MiB | 45,506 |

The hundreds-versus-tens-of-thousands directory layout took 13.4 times as long on 822 even though the file count was identical. The timed directory walk accounted for 1,149 ms of the dense layout's 1,209 ms median. The 821/822 time ranges overlap for every layout. On 822, the median exact-copy search, review, Trash, single-file restore and remaining-file restore on that dense layout were 15.0, 3.3, 31.2, 19.3 and 269.8 ms. The raw results also record incremental refresh, process CPU, RSS, physical footprint, attributed I/O and state bytes per stage.

Three further dense-layout scans used the packaged helper's `--profile` option. Those profiles attributed **74.9–78.4%** of sampled CPU to stacks under `ebb_openat` and **12.6–17.4%** to stacks under `ebb_bulk`. The profile separates the directory-opening path from the bulk reader. It still includes their Go-to-C call boundary and kernel work together. All three profiled runs enumerated all 55,032 files and 55,279 directories with zero reported read problems. Profile-enabled timings are omitted from the comparison above.

## Browse foreground

Build 782 is the retained AppKit Contents milestone. Three measured pairs after a warmup compared it and 822 using the same 16,800-file fixture. All 60 actions reached their Accessibility-verified destinations, kept the window bounds at both endpoints and passed foreground/uncovered checks. The input route uses synthetic pointer motion and clicks for Blocks and Columns and Accessibility presses for section and mode switches. The WindowServer stream reports the first sampled workspace change and the later pixel signatures.

| First sampled change | 782 median (range) | 822 median (range) |
| --- | ---: | ---: |
| Blocks hover | 13.6 (12.9–15.2) ms | 22.2 (22.2–25.8) ms |
| Blocks enter folder | 118.6 (112.4–151.3) ms | 132.4 (112.0–137.7) ms |
| Blocks parent | 94.6 (74.6–100.1) ms | 103.5 (100.0–116.6) ms |
| Columns hover | 16.0 (11.8–22.4) ms | 12.7 (12.7–15.1) ms |
| Columns enter folder | 94.1 (92.9–111.2) ms | 98.6 (93.9–105.5) ms |
| Columns parent | 88.6 (73.6–93.9) ms | 96.5 (67.5–112.8) ms |

On 822, the ten-action route accumulated 1,426 ms desktop CPU and 3.79 ms helper CPU at the median. Lifetime physical peaks were 55.34 and 12.05 MiB. A changed signature can include minor antialiasing and color differences. The first changed frame and the last changed signature are both distinct from display scan-out and verified destination pixels.

The opt-in pixel diagnostic added two measured pairs, another 40 verified actions. It records the largest 8-bit RGB channel difference and the count of sampled pixels whose difference exceeds 24. On 822, Blocks folder entry changed 2,696 of 5,115 sampled pixels above that threshold at 118.8 and 126.2 ms. The exact signature kept changing through 316.1 and 324.3 ms, but every later sampled channel difference was at most 1/255. Both parent returns also made their large change in one sampled frame, followed by differences of at most 1/255. Columns folder entry had one changed signature in each run. In this replay the long Blocks signature tail describes tiny pixel differences. The first visible response remains the larger timing cost. Capture samples the workspace interior on a sparse grid. Full-frame geometry between samples, physical presentation and any frames skipped by capture remain open.

## Repeated duplicate photo previews

Each build completed two measured 20-cycle routes with a warmup. Each measured route checked 63 Accessibility actions across Storage, Exact Copies, three verified PNG previews and copy navigation on a 32-file fixture. The benchmark performed no frame capture. It sampled both processes after each cycle and again after returning to Storage. Each helper exited, and the four photo and saved-file fingerprints matched.

Build 822 used a median 9.83 s desktop CPU over about 34 s of elapsed route time. Helper CPU was 3.94 ms. Desktop physical footprint rose from 39.3–39.4 MiB before the route to 64.8–68.2 MiB after the first cycle. It rose another 5.9 and 7.9 MiB between cycles 5 and 20 in the two measured runs, then settled at 72.4 and 75.6 MiB. Build 821 rose 5.8 MiB in one run and 0.5 MiB in the other over the same cycles. The helper's footprint stayed within 0.10 MiB of its starting sample in both 822 runs. Desktop descriptors went from 21 to 19, and helper descriptors went from 44 to 39 by the settled sample. Thread counts stayed level or fell.

The repeatable desktop increase warrants allocation attribution. A short settling interval and Accessibility-driven tests leave framework ownership, longer recovery, and leak classification open. The raw measurements include RSS, wakeups, reads and writes per cycle.

## Window idle with the menu bar enabled

Build 822 completed two measured open, minimize, close and reopen sequences after a warmup on the wide scan. Each state settled for three seconds and then sampled both processes for three seconds. Window visibility and menu access were verified between samples.

| Window state | Desktop / helper CPU per sample | Desktop / helper physical footprint |
| --- | ---: | ---: |
| Open | 3.15 / 0.00 ms | 41.26 / 11.07 MiB |
| Minimized | 20.59 / 1.85 ms | 41.56 / 11.09 MiB |
| Closed | 0.42 / 0.00 ms | 38.35 / 11.09 MiB |

These short sample medians are specific to the fixed state order. The two runs showed 21 desktop descriptors and 44 helper descriptors in all three states. Neither process was attributed disk I/O during these sample windows. The saved workspace reopened in 237–286 ms with the same desktop and helper process identities. Both helpers stopped after quit.

## Evidence and remaining verification

The updated Swift probe passed Swift 6 type-checking with warnings treated as errors. The pixel diagnostic is enabled with `EBB_QA_CAPTURE_PIXEL_DELTAS=1` on the existing `native-launch-benchmark.py --navigation-route browse-pointer` command. It records sampled RGB changes as a separate field. All measured Browse runs kept foreground visibility, matched final destinations and preserved saved files. This baseline leaves display presentation, long-run preview allocation ownership, cold OS caches, physical external media and energy/GPU attribution open.

[Launch and idle data](../../dist/native/Comparisons/821-822/Performance/startup.json) · [Browse comparison](../../dist/native/Comparisons/821-822/Performance/browse.json) · [Browse pixel diagnostic](../../dist/native/Comparisons/821-822/Performance/browse-pixels.json) · [Dense scan data](../../dist/native/Comparisons/821-822/Performance/folders.json) · [Dense scan CPU profile](../../dist/native/Comparisons/821-822/Performance/scan-2-cum.txt) · [Preview resources](../../dist/native/Comparisons/821-822/Performance/duplicate-resources.json) · [Window states](../../dist/native/Comparisons/821-822/Performance/window-idle.json)
