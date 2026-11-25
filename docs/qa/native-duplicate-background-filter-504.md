# Keep Duplicate filters responsive on large results

November 25, 2026. Prepared app **0.8.258 /504**.

Filtering and sorting a result with over 128 groups or 512 copy paths runs on one worker owned by the Duplicates page. Smaller results update inline. The same search can keep its previously displayed rows while the filter changes. Review becomes available when the filter and result captured by that view match the current committed projection.

## Measurement

The optimized production projection code from each build filtered and alphabetized 10,000 groups of three copies. Each executable rotated three equivalent queries, discarding its first five iterations before measuring 26. The second pair reverses the execution order. Results report the midpoint of the two run medians.

| Scope | 503 | 504 |
| --- | ---: | ---: |
| Main-actor call before the page can render again | 57.09 ms | <0.01 ms |
| Filtered projection available | 57.09 ms | 62.41 ms |
| Highest ready-time p95 across the two runs | 64.39 ms | 66.54 ms |

The work and ready-state checksums agreed. The background path can return the pending state before the finished sort. Window drawing, native table updates and full input-to-display delay are outside this benchmark.

## Verification

- Controlled holds exercise a filter that is pending, delivers out of order, and finishes after cancellation. A drawn pending view carries no review request even after a later completion. When the underlying search changes, its old rows are excluded from the replacement view. A keeper change while the worker is running is reflected in the newly displayed estimate.
- The signed app opened a real isolated scan containing 144 groups and 288 authored files. Studio and Field each returned 72 groups, a missing term returned zero with Review disabled, and Studio 042.txt returned one group. Compare and Groups shared the same filter. After keeping Archive, the review contained only Originals/Studio 042.txt. Discard retained the exact query and cleared the review.
- All 288 input hashes and the saved scan matched. No live cleanup was recorded. The full Swift run reported 926 XCTest cases with seven opt-in skips and zero failures, plus 284 Swift Testing passes. The exact bundled helper passed the native smoke tests. The prepared 504 and isolated fixture signatures passed. The 503 executable, metadata and helper hashes matched.
