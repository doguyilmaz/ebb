# Selecting packages in Apps and Homebrew

Build **0.8.630 (876)** indexes the package identities in a large installed or filtered list when that list is prepared. Showing the complete inventory reuses its ordered rows and index. Selecting a package, restoring the scroll anchor and showing an activity target use the current list. Small lists keep their linear lookup. Apps → Library looks up each application by its declared path in the current Homebrew inventory. A path claimed by multiple packages has no owner link. Reading a replacement inventory retires old positions and ownership.

## Navigation timings

Two optimized executables linked the respective 875 and 876 Swift modules. Each received the same generated inventory of application casks. After a warm-up, five fresh processes per build ran in alternating order for each size. Each process selected 128 near-end rows per browser and verified the selected package and native row. It also checked one managed and one unknown app path 64 times each. For each full pane it then selected 16 distant packages in a 900 × 704 mounted AppKit window, laid out the view and verified the table selection. The panel value is the median of the last 15 selections. It measures synchronous layout and excludes display presentation. All times below are milliseconds unless the row specifies another unit.

| Median | 192 packages, 875 → 876 | 2,000 packages, 875 → 876 |
| --- | ---: | ---: |
| Homebrew selection | 0.092 → 0.010 | 1.097 → 0.010 |
| Apps selection | 0.088 → 0.007 | 1.099 → 0.008 |
| Library path lookup | 0.026 → 0.003 | 0.233 → 0.003 |
| Homebrew panel layout | 12.273 → 12.079 | 15.056 → 12.539 |
| Apps panel layout | 10.824 → 10.979 | 14.872 → 10.932 |
| Publish inventory | 2.098 → 2.244 | 5.559 → 7.225 |
| Show both full lists | 0.256 → 0.027 | 2.399 → 0.120 |
| Whole probe CPU (s) | 0.620 → 0.600 | 1.080 → 0.670 |
| Whole probe peak RSS (MiB) | 86.172 → 86.125 | 98.531 → 99.000 |

The inventory publication timing includes both view models receiving the already decoded inventory. At 2,000 packages, building the indices during publication cost an additional 1.7 ms. At 192 packages the full-panel medians stayed within 0.2 ms of the earlier build. CPU and RSS cover the complete process including fixture decoding, AppKit initialization and both mounted panels. [Individual trials](../../dist/native/Comparisons/875-876/navigation.json)

## Repeated page changes

The 876 workspace alternated between Apps → Updates and Homebrew with 2,000 synthetic packages. Every visit verified the active table, its data source, row count and selected row. After 32 round trips with different targets, ordinary process footprint went from **51.9 to 57.6 MiB**. A separate run returning to the same two packages for 64 round trips went from **50.8 to 51.8 MiB**. Of 128 observations of a table and its coordinator, 1 table and 1 coordinator references still resolved at the final sample.

With lightweight malloc stack logging enabled, the same changing-target route measured 121.0 and 304.8 MiB after one and 32 round trips. Apple’s leaks tool reported 14,304 and 14,304 leaked bytes at those samples. Its root stacks led to App Intents and LinkServices XPC connection creation. Ordinary footprint growth remains visible and requires a longer foreground run. [Process samples](../../dist/native/Comparisons/875-876/memory.json) · [First report](../../dist/native/Comparisons/875-876/leaks-1.txt.gz) · [Last report](../../dist/native/Comparisons/875-876/leaks-32.txt.gz)

## Checks

61 XCTest cases and 63 Swift Testing cases passed in the optimized build. The mounted regression selects alternating ends of both lists. The owner fixture starts with one claimant, adds two other packages declaring the same path and then replaces them with one updated owner. It verifies that the open action follows the current owner only when unambiguous. Existing checks exercise offscreen reveal, filters, installation switching, cancellation, stale review, activity feedback and result verification. The comparison bundle passed strict deep signature verification. No host package operation ran.

The full optimized run executed 1,306 XCTest cases (8 fixture-dependent skips) and 385 Swift Testing cases with zero failures. All 8 opt-in cases passed in separate runs against the same test bundle. Those runs covered a signed universal app fixture, visible Quick Actions placement, a 16,384-group duplicate ranking check, scoped duplicate Trash and Undo, removed-app observation, native image catalogue reads and visual image/PDF comparison. The distribution plist and both Mach-O binaries declare macOS 12.0. [Release checks and helper identity](../../dist/native/Comparisons/875-876/verification.json)
