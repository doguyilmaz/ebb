# Single-helper selected-folder checks on build 660

The signed 660 helper scanned one generated local APFS root with 24,001 files and 24,101 directories. Five measured runs followed one warmup on a Mac14,9 with macOS 26.7.1 and warm OS caches. Each run opened one helper, warmed a bound scan, checked a quiet journal, edited one file and checked again. It then quit the helper, reopened the same saved scan and repeated the check. At most one fixture helper ran at a time.

| Median measurement | Quiet | One edited file | Newly reopened helper |
| --- | ---: | ---: | ---: |
| Result observed, ms (range) | 91 (74–104) | 134 (132–143) | 424 (420–444) |
| Filesystem walk, ms | 0.16 | 0.89 | 379.84 |
| Folders relisted | 0 | 1 | 24,101 |
| Helper CPU during operation, ms | 17.13 | 32.31 | 1,673.38 |
| Peak sampled RSS during operation, MiB | 43.63 | 44.75 | 43.88 |
| Physical footprint one second later, MiB | 26.73 | 21.94 | 21.88 |
| Attributed read/write during operation, KiB | 0 / 16 | 0 / 160 | 0 / 156 |
| Helper CPU in the following second, ms | 0.29 | 0.45 | 7.09 |
| Interrupt wakeups in the following second | 59 | 60 | 114 |

During the one-second observation after each result, attributed reads and writes stayed at zero in every measured run. Maximum attributed reads during operations were 0, 8 and 32 KiB respectively. RSS is sampled on each status read. The raw lifetime footprint peak can include baseline preparation. This probe covers short settling after a scan, with sustained usage and retained allocations measured separately.

The edited file's change was visible in the journal a median 14.1 ms after writing. The benchmark then requested the scan and first observed its analyzing phase about 107 ms into the request. The actual directory walk took below 1.3 ms. The journal delivery before the request, the checking phase after admission and the saved result are separate observations. The results indicate where to trace further. The probe polls about every 10 ms and does not directly measure the private delivery confirmation or exact time spent saving.

The observed saved metadata change and the API result were within about 1 ms in every run. If the metadata changed during the final status request, the next stat detects it after observing the API result. The raw samples preserve that polling ambiguity.

Quiet checks retained the original tree file identity. Edited checks reported the exact file allocation. The reopened helper retained the saved scan identity and safely performed a full scan because its in-process baseline had ended. The full scan's reachable recorded fields and edited file digest matched the previous result. The large CPU cost on reopen comes with the observed full filesystem walk.

Run `python3 scripts/native-single-refresh-benchmark.py SIGNED_HELPER OUTPUT`. The runner compiles the counter sampler against local macOS headers and uses the repo tree reader for verification. The existing paired benchmark also passed a 2,400-folder compatibility run. [Raw measurements](native-single-refresh-660.json).
