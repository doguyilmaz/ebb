# Browse wide folders without repeated tree lookups

Build **0.8.307 /553** indexes the saved names in the open directory once. The helper can recognize a live entry already represented by the saved scan without traversing its ancestors and searching its siblings on every visit. It tests the search before creating a candidate row and computes notes, findings and reclaimable bytes for stored rows only after selecting the results. The bounded ordering and the final protection projection still apply to the same rows.

## Paired measurements

Both ad-hoc-signed packaged helpers read the same saved snapshot and generated source on an Apple M2 Pro with locally warmed APFS metadata. The root was three levels above the measured folders. The ordinary fixture had 80 stored subfolders and 160 folded files. The wide fixture had 3,500 stored subfolders and 7,000 folded files. After the full scan, one saved directory was removed and one folded file grew to 2 MiB. A new directory and a symlink were added. The wide response reported 10,499 items, three live changes and zero unreadable entries.

The bound run captured the selected root and performed the full scan through `/storage/selection` and `/storage/scans`. The unbound control used a full CLI scan. Each row is the median of seven measured `/directory` requests per helper after two warm-ups. The helper order alternated and the timer includes loopback transport and JSON decoding.

| Request | Bound 552 → 553 | Unbound 552 → 553 |
| --- | ---: | ---: |
| Ordinary, 120 rows | 1.66 → 1.48 ms | 2.04 → 1.97 ms |
| Wide, 120 rows | 114.54 → 20.40 ms | 115.76 → 24.28 ms |
| Wide, filename search, 25 rows | 114.16 → 19.62 ms | 116.67 → 19.99 ms |
| Wide, one stored folder with a note | 115.32 → 19.85 ms | 115.73 → 21.24 ms |
| Wide, no search matches | 118.45 → 21.90 ms | 119.14 → 22.88 ms |

In the bound run the seven wide-list samples were **114.9, 116.6, 114.5, 113.5, 113.2, 115.7, 111.0 ms** for 552 and **19.5, 23.8, 21.9, 20.4, 18.5, 21.9, 17.2 ms** for 553. Across the full 46-request sequence, including warm-ups and the protected-path check, process CPU fell from 4.48 to 0.86 s for the bound run and from 4.53 to 0.91 s for the unbound run. End-of-run RSS samples were 25.8 → 25.3 MiB and 27.1 → 26.0 MiB respectively. These are endpoint measurements and end-of-run RSS samples. Cold caches, scan time, peak memory and desktop frame timing have separate verification scopes.

## Correctness

- Every paired decoded response matched, including paths, ordering, exact notes and protection, totals, reported changes and truncation. A protected folded file retained its exact path and folder-rule marker. Neither comparison registered a cleanup operation or a review.
- The API regression checks the returned subset, size ties, zero reclaimable bytes for hard links, retained scan metadata for an absent stored folder, and the flags for new large or non-file entries. The existing bound Browse test still refuses a replaced scan root and keeps the earlier saved list inspectable.
- All 30 Go test packages passed, along with `go vet ./...` and the full app and server race suites. The prepared 553 bundle passed strict signature validation. The previous 552 binary, helper and property-list hashes matched.
- The signed helper passed selected-root capture, scan and rescan, replacement refusal and explicit recovery. The Swift native integration runner passed against the same packaged helper using its isolated demo home. It exercised scan, local authorization, exact review targets, Trash and byte-for-byte Undo, duplicate keeper verification and concurrent helper ownership.
