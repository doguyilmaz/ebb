# Filtering a name-sorted Browse list

Build **0.8.649 (895)** keeps the full Finder name order while a local filter is active. Both the saved folder list and Large files reuse it. The native table projects the remaining indices into the filtered source. Broadening or clearing the search can reuse the same order. An initial large name sort prepares the inventory off the main actor, including when the user starts sorting in an existing search. A first load with a narrow filter can therefore prepare more filenames before publishing its results. For a live folder the engine continues to supply the matches.

The cache follows the active inventory and locale. Before reusing an order from another response, the table checks every item and the exact UTF-8 spelling of each path and filename. Tests replace an earlier file with a read-only file at the same path, supply a canonically equivalent filename with different bytes, and exercise sorting with both a highlighted row and a separate cleanup selection.

## Work performed on the main actor

Two debug XCTest binaries ran five alternating pairs on the same Mac. Each process tested both local result sources with 2,000 shuffled filenames. Values are median milliseconds for changing the filter and obtaining the ordered rows. Every step verified every returned row against the full independent Finder order and the filtered source against the incoming inventory.

| Search | 894 ms | 895 ms |
| --- | ---: | ---: |
| h | 9.301 | 2.513 |
| ha | 9.727 | 3.011 |
| har | 4.948 | 3.005 |
| édition 18 | 5.847 | 4.918 |
| No matches | 2.831 | 2.750 |
| Clear | 26.856 | 0.006 |

## Foreground Large files

Each strictly verified release bundle was staged with its own application identity and temporary sandbox. Its bundled helper scanned 2,000 local APFS file clones. Each session sorted by Name, checked Harbor 0.mov, typed two search terms and cleared the field twice. The probe checked the current search text, count, first filename and the same checked row after clearing. Entry names, file identities, sizes and modification/change times matched after every session.

| Search | Rows | 894 ready ms | 895 ready ms | 894 desktop CPU ms | 895 desktop CPU ms | 894 footprint MiB | 895 footprint MiB |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Horizon | 1333 | 147.73 | 144.10 | 122.38 | 112.18 | 62.75 | 62.63 |
| Harbor 18 | 39 | 98.13 | 101.02 | 77.47 | 77.75 | 62.70 | 62.83 |
| Clear | 2000 | 109.71 | 102.19 | 77.33 | 70.68 | 62.75 | 62.91 |

Six observations per search and build came from three fresh sessions per build, with build order alternating across pairs. Ready time includes targeted keyboard-event delivery, native layout and accessibility polling. Footprint is sampled at the end of each action. It does not measure peak memory or long-session growth. Physical frame deadlines and a first read with cold storage caches remain open.

All 73 focused native tests passed. [Projection timings](../../dist/native/Comparisons/894-895/projection.json) · [Foreground timings, CPU, memory and executable fingerprints](../../dist/native/Comparisons/894-895/signed-large-files.json).
