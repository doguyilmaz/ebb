# Stop a scan with pending directories

The scan builder now discards its pending directory jobs when it observes cancellation. A queued job releases its parent directory reference without taking a buffer, joining the path or sending a cancellation result through the completed-work channel. In-flight readers still finish and release their own descriptors before the scan reports completion. The builder finishes processing batches already received and the app keeps the previous saved scan.

The Darwin regression starts one held reader and queues 1,023 jobs sharing its real directory descriptor. The earlier source still held all 1,024 references one second after Stop while the reader remained held. The candidate keeps only the reader's reference. Completion stays pending until the reader returns, then the open-directory count reaches zero. The candidate passed 20 repetitions, all 30 Go test packages, and the walk, app, server and daemon race suites.

## Reproduction

The engine benchmark runs `BenchmarkStopQueuedDirectories` with 250,000 pre-queued jobs. The timer starts after the sole reader enters its held read and ends after `Wait`. The test verifies cancellation and descriptor retirement. Jobs have no disk reads in this control.

The packaged benchmark starts a bound scan of a generated wide APFS folder. It sends the actual Stop request once the service reports the directory count with the attempt still active. Each repetition verifies the previously saved scan metadata, inode, modification time and SHA-256 of both saved files. At the end, both helper builds retry the complete scan and compare the saved tree by path and node fields. Timings at this layer include the local HTTP request and polling interval. Counters record the helper separately.

## Paired results

Apple Silicon Mac14,9, macOS 26.7.1, AC power, no reported thermal warning. The signed **0.8.602 / 848** and **0.8.603 / 849** helpers ran an alternating warmup and seven measured pairs against one generated APFS tree. The samples use warm filesystem metadata. At Stop, both helpers reported 60,001 directories. File counts at that point varied from 445 to 1,808 in 848 and 915 to 4,387 in 849, based on the most recent scan progress sample.

| Observation | 848 median (range) | 849 median (range) |
| --- | ---: | ---: |
| Time from Stop request to observed idle | 48.19 ms (45.02–51.83) | 26.88 ms (26.54–28.77) |
| Helper CPU during that interval | 103.70 ms (89.59–115.35) | 18.39 ms (17.29–21.95) |
| Interrupt wakeups during that interval | 1,744 (1,535–1,912) | 19 (13–61) |
| Helper RSS immediately afterward | 66.02 MiB (60.61–66.03) | 62.19 MiB (60.78–63.28) |
| Helper physical footprint immediately afterward | 41.80 MiB (34.61–44.44) | 42.97 MiB (42.53–44.63) |

Stop acknowledgment itself remained below 2.21 ms. macOS attributed zero disk reads and writes during the measured Stop windows. The immediate physical footprint and lifetime peak ranges overlap. All stopped attempts preserved both previously saved files. The subsequent complete bound scans each returned 60,000 files and 60,001 directories, with identical saved-tree fingerprints and no read problems.

The pre-queued engine control had seven measured pairs of six iterations each, after warmups. Median duration was **62.729 → 1.035 ms**, with ranges of 51.848–143.594 and 1.009–2.411 ms. Allocations during the timed section fell from a median of 24,147,830 bytes to 1,261 bytes. This measures allocations made after Stop. The fixture's already allocated queue and the packaged process' physical footprint are separate measurements.

## Full scan and packaged checks

Three alternating pairs each scanned 55,032 generated files in ordinary, deep and dense layouts. Complete saved nodes, exact duplicate digests, reviewed Trash targets and restored file stamps matched. The ordinary and deep full-scan time ranges overlapped. The first dense series was slower in all three 849 pairs. A second seven-pair dense series with the starting order reversed did not repeat the difference. Results include the warm-cache runs and their order.

| Full scan control | 848 elapsed median (range) | 849 elapsed median (range) | 848 → 849 median CPU |
| --- | ---: | ---: | ---: |
| Ordinary | 85.8 ms (82.9–87.7) | 84.6 ms (83.9–89.3) | 0.16 → 0.16 s |
| Deep | 162.5 ms (157.2–162.7) | 159.9 ms (157.3–255.1) | 0.52 → 0.52 s |
| Dense, initial | 1,004.8 ms (934.4–1,015.7) | 1,113.1 ms (943.5–1,155.6) | 3.79 → 3.98 s |
| Dense, reversed start order | 1,091.0 ms (965.5–1,180.8) | 1,020.6 ms (967.2–1,073.2) | 3.88 → 3.86 s |

The second dense series' peak physical footprint medians were 25.42 and 25.99 MiB, with ranges of 24.72–26.94 and 23.84–27.74 MiB. These controls establish equal output and mixed timings for complete scans. The reproducible time and CPU improvement applies to stopping the pending scan.

The candidate passed strict bundle signature verification and all seven packaged-helper checks. A signed-launch smoke also mounted the wide saved workspace, checked fixture fingerprints and observed both helpers exit after quit. The single launch pair is a functional check. Physical Stop interaction, cold caches, external providers, frame pacing and sustained leak checks remain open.

[Comparison chart](../../dist/native/Comparisons/848-849/comparison.html) · [Stop samples](../../dist/native/Comparisons/848-849/bound-stop.json) · [Queue samples](../../dist/native/Comparisons/848-849/queue.json) · [Dense repeat](../../dist/native/Comparisons/848-849/workload-folders-repeat.json) · [Launch checks](../../dist/native/Comparisons/848-849/launch.json) · [Helper checks](../../dist/native/Comparisons/848-849/helper-smoke.log)
