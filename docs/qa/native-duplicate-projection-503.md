# Update duplicate estimates when a keeper changes

November 25, 2026. Prepared app **0.8.257 /503**.

Choose a copy to keep without reapplying the result search. The footer retains its current total until a choice changes the estimate. When the estimate changes, Extra space updates the order. Name and Copies keep their order. The native matches list reloads only affected rows when their positions stay the same. Existing result identities and filter scope still determine the review targets.

## Controlled measurement

The benchmark uses the production Swift filter and projection source from 502 and 503, compiled with optimization against the same EbbCore module. It constructs 10,000 matching groups of three copies, applies the same path and type filter and changes one keeper at a time. The second pair reverses the execution order. Each run discards its first five iterations and measures the next 31. The reported numbers are the median of the two run medians.

| Projection and total on the main actor | 502 | 503 |
| --- | ---: | ---: |
| Extra space, keeper changes and estimate stays equal | 29.65 ms | 0.61 ms |
| Extra space, keeper changes both estimate and ranking | 25.00 ms | 0.83 ms |
| Name, keeper changes the estimate | 58.22 ms | 0.59 ms |
| Copies, keeper changes the estimate | 23.23 ms | 0.61 ms |
| Extra space, repeat read with the same inputs | 1.23 ms | <0.01 ms |
| Establish a new Name projection | 58.76 ms | 56.61 ms |

All workload checksums agree. For estimate-changing Extra space updates, the higher of the two run p95 values is 34.76 ms on 502 and 1.47 ms on 503. The fixture measures projection and summary work. Render time, cold filter typing and whole-app CPU or memory need their own measurements.

## Live verification

- The signed desktop build and its helper found two real duplicate groups in an isolated APFS fixture. The three Audience copies had identical content, with one file occupying fewer blocks. Keeping Backup changed the displayed combined estimate from 8.1 MB to 7.3 MB and moved Session above Audience in Extra space. The same Audience match stayed selected.
- Sorting by Name and keeping the equally allocated Original left the order and total steady. The Audience filter showed 1 of 2 matches and a 3.4 MB estimate. Its review listed Archive and Backup, and the retained copy was Original. Discard returned to the same filtered result with no saved review. All five SHA-256 values and the saved scan matched, and the live journey produced no operation log.
- The targeted suite covered identical estimates, changed estimates across all sort modes, repeated IDs, result replacement at the same timestamp, scoped review and native row reloads. The full run reported 923 XCTest cases with seven opt-in skips and zero failures, plus 284 passing Swift Testing cases. The exact packaged helper passed native smoke and the separate folder test, covering verified keeper paths, changed-file refusal and byte-for-byte Undo. Both prepared app signatures and the 502 package hashes matched.
