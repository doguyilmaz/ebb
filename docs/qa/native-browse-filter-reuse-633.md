# Reuse local Browse filter results, build 633

Saved list and Large files retain the last local name-filter result for the active source. The table, empty state, footer and file detail lookup can reuse it. A new filter, listing delivery or locale clears or replaces the retained result. A same-query delivery still supplies new file sizes and protection information. The live list continues to display the engine’s matches.

## Measurements

The Release test uses 2,000 recorded rows with accented Latin and Japanese names on an Apple M2 Pro running macOS 26.7.1. It compares the previous per-read name filter with the production retained read for the same query after the initial projection. Each run alternates the two implementations across nine samples of 80 reads. The 286 matching rows have the same values and order in both paths.

| Run | Previous filter per read | Retained result per read |
| --- | ---: | ---: |
| Browse and native table test run | 5.847 ms | 1.399 µs |
| Standalone repeat | 5.155 ms | 1.460 µs |

These are median in-process projection times on already loaded data. First-query latency, disk reads and physical frame pacing remain unmeasured by this test. The benchmark runs with `EBB_BROWSE_FILTER_BENCHMARK=1` and `--filter testRepeatedRecordedMatchesKeepExactOrdering` in the Release test configuration.

## Verification

- 53 focused Release tests passed across Browse first entry, file details, native tables and local filters. The local filter tests cover switches between sources, the same query delivering changed protection, clearing a filter, invalidating a result, and preserving live engine matches.
- The Release compiler required an explicit request snapshot and sendable capture in the desktop URL test fixture. It now uses the same pattern as the review fixture and checks cancellation before delivering callbacks.
- The full Release run passed 1,059 XCTest cases and 325 Swift Testing cases with zero failures and seven opt-in skips.
- Build 633 passed strict deep signature verification and the five packaged bound-scan checks. The full native integration smoke also passed against its packaged helper in a disposable Demo home, including file queries, approval, Trash and exact-byte undo. The build 632 executables and bundle metadata matched their recorded hashes.
