# Choosing which duplicate stays

When someone searches for copies of a file, the engine orders that reference first and the native comparison initially keeps it. Choosing a different keeper can put the reference itself into the proposed Trash review. Build 0.8.625 (871) shows that consequence beside the reference path. Unchecking the original or skipping its match changes that status back to staying in place. Two files named Studio.pdf in different folders exercise all four states in the mounted comparison.

## File identity

A normal Swift string comparison treats the composed and decomposed spellings of Café as equal. A verified match could consequently carry a manual keeper choice after the underlying path bytes changed. The earlier build reproduced this with matching content and file stamps. The new version compares path bytes when replacing a result and when carrying a choice. A changed match that overlaps an edited match needs deliberate inclusion again. If simultaneously selected rows or copies have paths that the selection controls cannot distinguish, review stops before a plan request. Other unambiguous matches remain reviewable separately. These filename tests use constructed search results to cover storage that preserves both spellings.

## Cost of updating the review count

The release-mode fixture contains 16,000 matches with three copies each. Each of 80 edits skips one match and leaves one extra file in another. The old footer filtered and copied the visible group array on every update. The new footer uses the existing group-position index and resolves the full set of included IDs when the user opens review. Earlier results with repeated IDs use a row-by-row fallback. The benchmark checks the byte and copy totals after every edit, then checks the final membership separately.

Five fresh release XCTest processes for each version measured the same 80 updates. The median elapsed time was **140.78 ms in 870 and 0.234 ms in 871**. Whole-process median peak physical footprint was 18.8 and 17.6 MiB respectively, including fixture creation and checks. A separate single-run keeper-ranking check took 24.3 ms versus 21.7 ms for 96 short rank moves and 92.9 versus 85.8 ms for 96 long moves. It produced identical totals. The sparse-update improvement concerns the footer calculation. [Before](../../dist/native/Comparisons/870-871/bench-before.txt) · [After](../../dist/native/Comparisons/870-871/bench-after.txt) · [Focused tests and keeper timings](../../dist/native/Comparisons/870-871/focused.txt)

## Review and recovery

All 63 selected Swift tests passed, including the opt-in keeper benchmark run separately. The Go reference-search tests passed. The new cases exercise stale choices, ambiguous paths and the visible reference status. [Earlier behavior](../../dist/native/Comparisons/870-871/regressions.txt) · [Two copies with the same name](../../dist/native/Comparisons/870-871/reference-selected.png) · [Light](../../dist/native/Comparisons/870-871/reference-1112-light.png) · [Dark](../../dist/native/Comparisons/870-871/reference-1112-dark.png)

The packaged helper ran against a temporary local home. For both small PNG and PDF pairs, the first review retained the reference, the swapped review targeted only the reference and unchecking that target produced no review. Discarding each draft preserved the fixture bytes. The same integration run exercised explicit Trash approval and byte-for-byte Undo for the larger fixture. The probe verified its own helper process and removed its temporary home after exit. [Helper result](../../dist/native/Comparisons/870-871/helper.json)

## Packaged navigation

After one warm-up each, both builds made two measured launches with three trips from Storage into Duplicates per launch. All 48 measured actions reached the expected destination and preserved the window bounds. Each capture had an unobscured foreground window. The source fingerprint survived and each helper exited. The fixture used four identical PNGs. [Frame and process samples](../../dist/native/Comparisons/870-871/navigation.json.gz)

| Build | Median input to first changed frame on entering Duplicates | Desktop CPU per three trips | Sampled desktop physical footprint |
| --- | ---: | ---: | ---: |
| 870 | 150.8 ms | 1.73 s | 64.4 MiB |
| 871 | 158.5 ms | 1.84 s | 63.2 MiB |

CPU increased in this short run. Whole-app CPU, sustained memory and physical frame pacing still need longer measurements.
