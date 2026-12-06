# First search on a saved scan

Build **0.8.235 /481** lets a canceled file search return while the engine is still loading the saved scan. The engine keeps one shared read and publishes it for the queries still waiting. An app-owned read also participates in shutdown drain, including publication. Searches with a previously loaded scan keep the existing path.

The engine buffers reads of the compressed snapshot in 128 KiB blocks. A tree without hardlink or clone groups uses its unique byte counts directly, avoiding an all-zero table with one entry per node. With shared groups present, the existing reclaimable-space calculation still applies.

## Paired measurement

The same benchmark was compiled into the 480 and 481 test binaries. It saves a generated one-million-file tree once per benchmark run, then starts with an empty in-memory scan on every iteration and checks a query that returns one file. Five pairs alternate the binaries on an Apple M2 Pro with Go 1.26.11.

| Metric | 480 median | 481 median |
| --- | ---: | ---: |
| Time per search | 309.45 ms | 295.35 ms |
| Allocated per search | 107,318,828 bytes | 99,442,756 bytes |
| Allocations per search | 34,103 | 34,105 |

The 7.51 MiB allocation reduction is consistent across the five pairs. The time ranges overlap at 294–337 ms for 480 and 295–330 ms for 481. A baseline allocation profile attributed about 8 MB per query to the table for shared bytes. The CPU profile included fixture setup and identified buffered reads of compressed data as a hot path. [Raw samples](native-cold-search-481.json).

Run the benchmark with `go test ./internal/app -run '^$' -bench '^BenchmarkColdSearchMillion$' -benchtime=500ms -benchmem`. The app cache starts empty, with the saved fixture already in the operating system's file cache. These samples measure saved scan loading and file search. A filesystem walk, peak resident memory, large trees with shared groups and foreground frame timing still need their own measurements.

## Correctness

- The held-read regression reproduced the wait after cancellation for both the query that started the read and a query that joined it. In 481 both return cancellation while the read is still blocked. An active query gets the expected scan and result from the same read. The shutdown check waits for the owned read, and the reader-failure check confirms the shared load is retired.
- The tree test checks the allocation-free accounting path with no shared groups and the result after adding a real hardlink group. The saved-scan tests also exercise concurrent publication, fallback and replacement.
- All 30 Go packages passed. The five affected packages passed under the race detector, and `go vet ./...` passed.
- Both signed helpers returned identical results for 33 HTTP requests against a scan written by 480. The queries cover plain and Unicode names, escaped punctuation, bracket patterns, absent targets and three result limits. The scan ID, three saved-state files and all 52 source files remained unchanged. Both bundles passed strict signature verification, and the recorded 480 bundle hashes matched.
- The exact helper in the 481 app completed the native integration sweep. The isolated fixture covers scan, file search, review and discard, Trash and byte-for-byte undo, and reuse of the engine process.
