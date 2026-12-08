# Direct timing of selected-folder scan stages

The diagnostic helper uses the 660 scan path and writes opt-in stage timings to its local log. The measurement uses one helper at a time on a Mac14,9 with macOS 26.7.1 and warm OS caches. Five observations per scenario follow a warmup. The generated fixture contains 24,001 files under 24,101 directories. Measurements are inside the helper. Each stage median is computed separately.

| Stage median, ms | Quiet | One edited file | Reopened helper |
| --- | ---: | ---: | ---: |
| Wait for previously scheduled history replay | <0.01 | 0.01 | — |
| Confirm live FSEvents delivery | 56.80 | 93.77 | — |
| Filesystem walk and processing | 0.16 | 0.66 | 377.89 |
| Inspect volume | 7.89 | 12.11 | 23.78 |
| Inspect cleanup findings | 1.29 | 1.60 | 1.83 |
| Write history snapshot and index | 4.20 | 5.98 | 4.15 |
| Save current scan metadata and tree if needed | 2.80 | 12.42 | 14.51 |
| Total inside helper | 73.95 | 138.23 | 430.77 |

Delivery confirmation ranged from 29–61 ms for quiet checks and 78–98 ms for edits. The harness waits for the edited path to appear in the journal before requesting a check, so these figures cover the subsequent positive delivery boundary. The stage includes any catch-up requested by the live watcher. Quiet checks kept the same immutable tree file. Edited checks relisted one directory. The reopened helper performed a full walk, and its recorded tree and file contents matched the edited result. [Raw stage and resource samples](native-scan-stages.json) and [signed helper baseline](native-single-refresh-660.md).

The last scan metadata and tree are saved as separate files. The flag that permits a bound incremental scan describes a clean in-process walk and is lost on restart. A persisted continuation would need to bind both saved files to the same verified scan and preserve the journal, root identity and storage-boundary checks. The diagnostic leaves the existing full-scan fallback in place.

Build a diagnostic helper with `go build -o DIAGNOSTIC_HELPER ./cmd/ebb`. Then run `python3 scripts/native-single-refresh-benchmark.py DIAGNOSTIC_HELPER OUTPUT --scan-timing`. The option sets `EBB_SCAN_TIMING=1` for the owned helper and joins stage records to verified scan IDs. The records contain timings and scan IDs. They omit source paths, names and error contents.

The 30 Go test packages passed, and the app package also passed under the race detector. Timings in this report come from the diagnostic helper built from source. The signed 660 package supplies the separate baseline above.
