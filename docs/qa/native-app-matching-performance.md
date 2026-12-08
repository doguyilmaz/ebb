# Warm app inventory matching

The engine lowercased each Library filename again for each installed app. With 250 apps and 10,000 mixed-case preference filenames, that repeated normalization dominated the warm inventory fixture. It now retains the original filename and its lowercase comparison form once per inventory. Matching predicates, exact returned paths and scan boundaries are unchanged; this does not introduce a global directory cache.

The same benchmark was run before and after on darwin/arm64 (Apple M2 Pro), three samples each, with 300 ms calibration. Median time fell from 247.5 ms to 80.4 ms (3.08×). Median allocated bytes fell from 117.6 MiB to 4.4 MiB (96.25%). These are synthetic warm function measurements, including directory enumeration, metadata cache checks, matching and sorting. They exclude HTTP, JSON and UI work, and do not measure a real disk scan, peak RSS or leaks. The existing Preview and installed daemon remained running; the machine was not isolated.

![Benchmark medians](../benchmarks/native-app-matching-2026-11-14.png)

[Raw samples and command](../benchmarks/native-app-matching-2026-11-14.json). The benchmark source uses `testing.B.TempDir` and empty preference files; its fixtures are automatically removed. No real app files are changed.

Validation: complete Go suite and `go vet ./...`; race detector for apps, cleanup and detection. Refined `0.7.2` / `226` packaged and passed strict deep signature verification. The native smoke used its packaged helper in an isolated home/port, including data-only Trash and byte-exact undo; it passed. No installed daemon or open Preview was replaced.
