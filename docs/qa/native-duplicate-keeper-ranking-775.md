# Changing a keeper in a large exact-copy result

Build **0.8.528 /774** scans all visible matches to update the recoverable-space estimate when one keeper changes. In the Extra space order it also sorts the whole visible result, even when the updated estimate leaves the group in the same position.

Build **0.8.529 /775** records the group positions as part of preparing the filter. A keeper change updates the affected groups and their exact estimates. In the Extra space order, a match that stays between its neighbours leaves the visible order in place. A single group that crosses other groups is inserted at its new rank. Batch changes use the existing sort and tie order. Older data with repeated group identifiers still considers every matching row.

The differential check compares every incremental result with a fresh projection of the same choices. It covers name, extra space and copy-count order, ties, moving up and down, mixed changes, clearing choices, filter matches and both totals. Existing tests cover a repeated identifier and held background filters. The benchmark also compares each workload's full order, copy count and exact byte checksum.

## Paired component measurement

The generated fixture contains 16,384 groups with two paths each. Each measured batch alternates one keeper 96 times. The four cases use Name order and the Extra space order with the group unchanged, moved by 12 positions or moved by 6,835 positions.

The two standalone probes compile the corresponding projection sources with Swift 6 optimization and link the same production EbbCore objects from the 775 release build. Six alternating pairs follow one warm-up pair. Every subprocess builds its own projection before measuring the repeated keeper choices. CPU and wall time cover the update loop. Peak RSS and physical footprint are for the process across all four cases. This fixture does not measure application rendering, disk operations or physical frame timing.

Measured on Apple M2 Pro, macOS 26.7.1 (25G241), with AC power. All entries are medians for 774 → 775.

| Result order and change | CPU per choice (µs) | Wall time for 96 choices (ms) | Initial preparation (ms) |
| --- | ---: | ---: | ---: |
| Name order | 1216.875 → 1.193 | 119.144 → 0.111 | 11.653 → 13.949 |
| Extra space, same rank | 1989.870 → 1.089 | 194.808 → 0.101 | 2.703 → 4.632 |
| Extra space, 12 ranks moved | 2352.297 → 277.099 | 226.800 → 26.750 | 2.436 → 3.961 |
| Extra space, 6,835 ranks moved | 2319.839 → 956.333 | 224.546 → 93.237 | 2.501 → 4.086 |

Peak process RSS moved from 30.22 MiB to 32.77 MiB. Peak physical footprint moved from 24.52 MiB to 27.05 MiB. The position index adds memory and preparation time. A group that moves still shifts the underlying arrays and updates the crossed positions.

## Verification

- Focused XCTest run reported 239 cases, with 235 passing and four skipped. The skipped cases were the opt-in benchmark and three live UI/helper tests enabled by dedicated scripts. The opt-in benchmark ran separately; the standalone paired measurements include the same fixture and equivalence assertions.
- The serial Swift Testing run passed 366 tests across 65 suites. The focused run separately passed three Swift Testing cases.
- Both prepared bundles passed deep, strict signature verification. Seven signed-helper checks passed, including bound duplicate search, refusal of a replacement folder, retention of earlier matches, and recovery after explicit selection. The review fixture confirmed byte-for-byte preservation after discarding the plan.
- Local comparison files are [the CPU chart](../../dist/native/Comparisons/774-775/benchmark.html) and [raw paired measurements and verification](../../dist/native/Comparisons/774-775/verification.json). Both builds are indexed in the [prepared comparison catalog](native-comparison-catalog.md).
