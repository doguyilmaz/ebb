# Limit macOS disk scheduling to scan workers

Build **0.8.577 / 823** applies the disk I/O policy on each directory reader's OS thread. A normal reader uses utility priority. A gentle reader uses throttle priority. The worker restores the previous thread policy before it leaves. Other helper operations continue using their own process and thread policy.

## Reproduced process-wide policy change

An isolated Darwin executable linked the scanner before and after this change. It set a known default disk policy in its own process, started a real 55,000-file APFS scan, and read the process policy before `Start`, while workers read files, and after `Wait`. Each mode scanned 55,276 directories and reported zero read problems.

| Mode | Earlier process policy, before / during / after | New process policy, before / during / after |
| --- | --- | --- |
| Normal | Default / Utility / Utility | Default / Default / Default |
| Gentle | Default / Throttle / Throttle | Default / Default / Default |

The Darwin regression reads the actual thread policy and verifies that a second OS thread retains its own policy while a gentle reader is active and after it finishes. It also verifies the calling thread's restoration.

## Scanner experiments

The packed helper CPU profile from build 822 identified opening directories as the main cost. On the same Apple Silicon host, we compared reader counts and tried opening directories through the Go Darwin `openat` wrapper. The wrapper experiment's seven-pair dense scan medians were 901.8 and 897.9 ms, with overlapping CPU and elapsed ranges. Five readers cut the dense normal run's full-scan median from 903.9 to 781.4 ms, with CPU rising from 3.50 to 3.93 s. Two scoped gentle readers reduced the dense median CPU from 3.60 to 2.40 s and raised the full scan median from 881.0 to 1,096.9 ms. The scope change addresses the policy reaching other helper work.

Seven measured CLI pairs after warmups compared signed helpers with four automatic readers, warm APFS metadata and the same 55,000 files. Each result fingerprint matches by path and saved node fields across both helpers. The test covers ordinary, deep and one-file-per-directory layouts. Selected full-scan medians follow.

| Layout | Mode | Earlier → scoped elapsed | Earlier → scoped CPU |
| --- | --- | ---: | ---: |
| Ordinary files | Normal | 160.7 → 160.5 ms | 0.45 → 0.45 s |
| Deep | Normal | 167.0 → 168.2 ms | 0.53 → 0.54 s |
| Dense | Normal | 890.4 → 884.3 ms | 3.63 → 3.60 s |
| Ordinary files | Gentle | 212.0 → 191.2 ms | 0.39 → 0.41 s |
| Deep | Gentle | 179.5 → 171.7 ms | 0.54 → 0.55 s |
| Dense | Gentle | 898.3 → 881.0 ms | 3.59 → 3.60 s |

All elapsed ranges overlap in these CLI comparisons. The dense gentle scan's median peak footprint was 22.31 → 23.42 MiB. The dense normal median was 22.55 → 21.88 MiB. The scoped helper in these CLI trials was built from the 823 source with the 822 version string for control. The packaged-helper measurements use the exact delivered binaries.

## Packaged selected-location scan

The locally signed 822 and 823 bundles each ran the exact packaged helper, one warmup and four measured pairs per mode on Mac14,9 with macOS 26.7.1. Each helper captured the APFS location identity and accepted the bound full scan through `/storage/scans`. The request stopwatch includes polling until the new saved tree is published. Process counters cover the same interval. All scans retained the selected identity, produced the same saved nodes and reported no read coverage issues.

| Mode | 822 elapsed median (range) | 823 elapsed median (range) | 822 → 823 median CPU | 822 → 823 median peak footprint |
| --- | ---: | ---: | ---: | ---: |
| Normal | 1,287 (1,130–1,402) ms | 1,286 (1,223–1,813) ms | 3.78 → 4.02 s | 32.13 → 33.12 MiB |
| Gentle | 1,173 (1,109–1,473) ms | 1,156 (1,134–1,185) ms | 3.90 → 4.00 s | 35.06 → 33.49 MiB |

Cold filesystem caches, other Macs, real providers and concurrent interactive file I/O latency remain unmeasured. The same-package native launch smoke mounted the saved dashboard and its folder map and verified helper shutdown and fixture preservation. Its single measured pair is a functional check.

All 30 Go packages with tests passed. The race suites for the scanner, app, HTTP server and daemon passed. The policy and automatic reader tests passed 20 repetitions. Seven packaged-helper checks covered bound selection, rescanning, stale-location refusal, exact duplicate matching, reviewed file actions and same-identity recovery.

[Process policy readings](../../dist/native/Comparisons/822-823/isolation.json) · [CLI normal runs](../../dist/native/Comparisons/822-823/isolation-normal.json) · [CLI gentle runs](../../dist/native/Comparisons/822-823/isolation-gentle.json) · [Bound scan samples](../../dist/native/Comparisons/822-823/bound.json) · [Package checks](../../dist/native/Comparisons/822-823/helper.txt) · [Finder comparison](<../../dist/Compare Apps/05 Önce ve sonra/822-823>)
