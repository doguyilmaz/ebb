# Choosing copies in large exact matches

Version 0.8.681 (927). The native Compare view reuses the current match’s copy offsets when changing the keeper or leaving an extra copy in place. For wide matches with unique paths it computes the allocation total once, then subtracts the recorded keeper and the copies left out. Unknown paths and a keeper appearing in the left-out list are handled explicitly. Small matches use the existing summation. An unrepresentable combined size also falls back to summing the extras directly.

Groups uses the same retained copy offsets to find a child of an expanded match. Its selected-match controls use the index of the displayed results. Older results with repeated group identifiers retain the first-match lookup.

A recorded filename and a canonically equivalent input can have different UTF-8 bytes. The keeper, comparison and include/exclude actions require the recorded spelling. The regression exercises both the small linear lookup and the wide indexed lookup. On the 926 source all six checks for the unrecorded spelling failed. Matches that actually contain indistinguishable paths continue to require inspection and remain ineligible for removal.

## Local measurements

Three separate optimized processes per build and workload. The run order was old/new, new/old, old/new, on the same Mac. Values are the median of the three observations. Peak resident memory includes the probe executable, runtime and test window where applicable.

| Workload | Measurement | 926 → 927 |
| --- | --- | ---: |
| 16,384 copies, 96 keeper changes and 192 exclusion changes | Process CPU for all cycles | 456.106 → 1.115 ms |
| Same | Wall time for all cycles | 456.930 → 1.136 ms |
| Same | Peak resident memory | 31.2 → 31.2 MiB |
| 8,192 copies, native outline | Mount and scroll to the final row | 58.80 → 55.88 ms |
| Same, 96 individual row selections with keeper, outline and estimate updates | Median update | 3.385 → 0.923 ms |
| Same | 95th percentile update | 3.782 → 1.154 ms |
| Same | Process CPU for all 96 updates | 334.27 → 95.01 ms |
| Same | Peak resident memory | 57.8 → 58.0 MiB |

Each run verified the retained path, the total allocation of the exact proposed extras and, for the outline, the selected row. The middle offscreen row remained unmaterialized. The probe calls AppKit selection and layout on the main thread. It does not time physical input delivery, frame presentation, file reads or hashing. Peak resident memory does not establish long-term retention.

[Paired chart](../../dist/native/Comparisons/926-927/decisions.html) · [Raw measurements](../../dist/native/Comparisons/926-927/measurements.json) · [Mounted workload](../../dist/native/Comparisons/926-927/probe.swift).

The isolated decision workload is also available with `EBB_DUPLICATE_DECISION_BENCH=1 swift test --package-path macos -c release --filter DuplicateCopyReviewTests/testWideMatchDecisionBenchmark`.

## Retention and verification

An isolated candidate process replaced or reset an 8,192-copy match 120 times. A weak reference to each previous comparison index was nil after replacement, and the current index was released on each reset. In this run the process footprint reached 13.5 MiB at cycle 50 and remained at that value at each ten-cycle sample through 120. The resident size in those samples was 33.5 MiB.

With malloc stack logging, `leaks --atExit` reported **0 bytes** for the 120-cycle model workload without initializing NSApplication. With AppKit initialized, the repeated workload reported 18,496 bytes, and the AppKit-only control reported 18,384 bytes. Both reports rooted three NSXPCConnection cycles in Apple's AppIntents process registry. The whole-app leak and long-session audits remain open. [Lifetime samples](../../dist/native/Comparisons/926-927/retention.csv) · [Leak report summaries](../../dist/native/Comparisons/926-927/leak-summary.json).

The first native run passed 109 XCTest cases and skipped one opt-in benchmark. A second run passed all 37 selected cases, including that benchmark. Coverage includes keeper and copy review, exact wire targets, old revisions, ambiguous spellings, native row virtualization, searches and large-result projections. Five engine tests covered folder-bound review, Trash and Undo, changed file/keeper and volume identity, owner expiry and mixed-request refusal. The signed 927 bundle passed strict verification and its packaged helper passed seven sandbox checks, including duplicate replacement refusal and unchanged fixture bytes after discarding a review.
