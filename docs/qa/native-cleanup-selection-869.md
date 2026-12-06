# Clean up selection across path filters

Build **0.8.623 (869)** keeps the checked draft visible during a path search. The footer waits for the search result before counting checked items outside the filter. A mixed selection offers **Uncheck N outside this view**. Choosing **Items shown** for a path search explains that a finding includes all its reviewable locations.

## Signed app walkthroughs

With five app-generated items checked, searching for `Library/Caches/` showed one match and four checked items outside the filter. Removing those four checks retained the one 4.2 MB cache item. Opening review showed the exact editor cache and its permanent-deletion warning. The fixture used its own home and helper. [Observed actions](../../dist/native/Comparisons/868-869/flow.log)

A second scan contained two reviewable cache directories in one finding. Searching for the editor path matched one finding. The bulk selection explained its scope. The resulting review listed both the editor and sibling cache directories, with a permanent-deletion warning. Discarding the review preserved SHA-256 fingerprints for all 23 fixture inputs and saved-scan files that were checked. [Observed paths and result](../../dist/native/Comparisons/868-869/whole.log)

Mounted-window checks cover the pending and settled footer at the same outline size, the whole-item inspector, protection and the light and dark selection panel. The earlier renders show the previous single-check fixture. The updated renders exercise a mixed selection. [Light](../../dist/native/Comparisons/868-869/after-panel-NSAppearanceNameAqua.png) · [Dark](../../dist/native/Comparisons/868-869/after-panel-NSAppearanceNameDarkAqua.png)

## Processing a large list

The category sort now calculates each category’s recorded size once. The page header reuses those sums. Recorded and review-size totals saturate at the maximum representable byte count. The unfiltered list also reuses its source array.

The optimized Swift grouping probe used both implementations with the same EbbCore types, 18 categories and deterministic hashing. It checked identical ordered categories and totals in every pair. The table reports median wall time across 15 paired repetitions after one warm-up, alternating the order. Each interval covers grouping, sorting and reading the resulting totals. [Samples in milliseconds](../../dist/native/Comparisons/868-869/sort.txt) · [Probe](../../dist/native/Comparisons/868-869/grouping-benchmark.swift)

| Findings | 868 | 869 |
| ---: | ---: | ---: |
| 180 | 0.029 ms | 0.027 ms |
| 1,800 | 0.208 ms | 0.196 ms |
| 18,000 | 1.986 ms | 1.819 ms |

## Full-window navigation

Three measured launches per build each made two Clean up → Apps → Storage circuits with the same saved fixture and 128 generated apps. All 36 destinations were verified, with the foreground workspace unobscured and the outer window bounds unchanged. The benchmark verified the fixture fingerprints and helper exit after each launch. [Process and frame samples](../../dist/native/Comparisons/868-869/navigation.json.gz)

| Median | 868 | 869 |
| --- | ---: | ---: |
| First Clean up entry, input to first changed workspace frame | 122.0 ms | 131.7 ms |
| Second Clean up entry, same measure | 88.1 ms | 89.7 ms |
| Desktop CPU for two circuits | 1.92 s | 2.00 s |
| Helper CPU for two circuits | 0.39 s | 0.41 s |
| Desktop peak physical footprint | 64.1 MiB | 64.1 MiB |
| Helper peak physical footprint | 12.1 MiB | 12.2 MiB |

The first changed workspace frame is a pixel observation. It can precede interactive readiness. These samples support a small reduction in list processing cost and do not establish faster navigation. The previously recorded Apps accessibility allocation growth remains open.

The full Swift package run passed 1,285 XCTest cases and 384 Swift Testing cases. Eight opt-in XCTest cases were skipped. [Totals and skip reasons](../../dist/native/Comparisons/868-869/suite.txt)
