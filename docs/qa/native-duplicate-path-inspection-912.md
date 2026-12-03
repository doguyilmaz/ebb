# Inspecting exact-copy paths with identical display names

A recorded result contains two files in the same folder, one named with U+00E9 and the other with U+0065 U+0301. Swift compares the path strings as equal. On the 911 source the rail showed the match, while the comparison pane reported “No matches in this view” and offered to clear the filter. The existing review check already refused a removal plan for these paths.

Build 912 opens both recorded entries. Each row can reveal its own path in Finder and show its original UTF-8 spelling, with non-ASCII bytes percent-encoded. In Groups the keeper and review controls for this match are inactive. A combined review directs the user to check the paths. Leaving that match out makes the ordinary matches available for review. Other equal filenames in different folders keep their usual comparison and keeper controls. [Native captures from the same fixture](../../dist/native/Comparisons/911-912/compare.html).

## Verification

87 distinct native tests passed across the comparison, layout, filtering, review and selection suites. Mounted tests cover the normal and expanded panes, the batch review footer and the transition back to a reviewable scope. Pressing both native Finder buttons in Groups delivered their respective original path bytes to the reveal callback. The encoding check round-trips both names and a literal percent sign. The store test confirms that including the ambiguous match sends zero plan requests.

The packaged helper also passed the temporary folder scan, duplicate search, location replacement, review and discard checks using ordinary files. The collision itself was tested from recorded result data. Creating a temporary exFAT disk image was denied by macOS. A physical or mounted normalization-sensitive volume and the resulting Finder selection remain unverified.

## Cost on large results

An initial implementation classified paths on decode. That added roughly 4 ms to a 32,768-file fixture. The shipping code classifies visible matches while preparing the results list and reuses that information when a keeper changes. The request validator checks paths independently before allowing a review.

Optimized Swift runners each decoded the same 32,768 records with either 16,384 pairs or 128 groups of 256. Each version ran twice in alternating order with six timed decodes per workload per process after warm-up. The table uses medians. Peak RSS covers both workloads over the lifetime of each runner.

| Workload | 911 elapsed / CPU | 912 elapsed / CPU |
| --- | ---: | ---: |
| 16,384 pairs | 80.30 / 80.15 ms | 81.28 / 81.14 ms |
| 128 groups | 49.09 / 48.84 ms | 48.57 / 48.48 ms |
| Peak process RSS | 65.3 MiB | 65.2 MiB |

The native projection benchmark independently changed the keeper 96 times in 16,384 matches. With the row staying in place in space order, the batch took 0.43 ms elapsed. Moving it 6,835 ranks took 363 ms total, about 3.8 ms per update. Each case prepared the projection once. These timings cover data processing. Foreground frame pacing is still open. [Decode samples](../../dist/native/Comparisons/911-912/decode.json), [initial implementation samples](../../dist/native/Comparisons/911-912/eager-decode.json), [benchmark source](../../dist/native/Comparisons/911-912/decode.swift).
