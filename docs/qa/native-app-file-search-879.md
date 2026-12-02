# Reviewing a long list of application files

In **0.8.633 (879)** the Apps inspector keeps one search result per inventory. The native outline, empty state and hidden-choice count use those same matches. Changing a checkbox in All files leaves the search intact. In Selected, the draft determines which rows appear. A new inspection starts with its own inventory. If a highlighted row disappears, its former position cannot toggle the next file. Protected lists locations that ebb excludes from the removal draft.

The narrow inspector renders All files, Selected, Protected, Find files and Choose files at 610 points. The layout test recognizes all five labels in the rendered window and checks the scroll viewport at 610 and 781 points in both appearances. [Light, protected file](../../dist/native/Comparisons/878-879/app-file-filter-kept-610-light.png) · [Dark, filtered selection](../../dist/native/Comparisons/878-879/app-file-filter-search-610-dark.png)

## Filter work per checkbox change

On an Apple M2 Pro, five fresh optimized Swift processes per build ran in alternating order. Each loaded the same synthetic app with 4,096 cache files. A name search matched 1,024 files. The first calculation checked the number of matched files. Each of the next 33 changes checked the empty-state result and the number of hidden selected files. Each run discarded its first change. The table reports the median across runs. CPU and peak resident memory cover the full probe, including creation of the inventory.

| Measurement | 0.8.632 (878) | 0.8.633 (879) |
| --- | ---: | ---: |
| First search and count check | 26.32 ms | 11.65 ms |
| Checkbox with search active, median | 52.37 ms | <0.01 ms |
| Checkbox with search active, p95 | 56.08 ms | <0.01 ms |
| Checkbox in All files, median | 0.84 ms | <0.01 ms |
| Process CPU time | 1.85 s | 0.06 s |
| Peak resident memory | 13.45 MiB | 12.97 MiB |

The probe measures synchronous filter work. A separate debug test drove the same checkbox sequence through the AppKit outline coordinator and checked its 1,025 visible rows on every filtered update. That median was 59.58 ms on 878 and 0.023 ms on 879. Window presentation and inspection I/O are outside both timings. [Optimized process samples](../../dist/native/Comparisons/878-879/filter-probe.json)

## Removal and lifetime checks

123 focused Swift tests passed, covering saved and live app inspections, filtered selections, stale menus, returning from a hidden selection and the exact paths and actions in a removal review. Searching for another name released the preceding filtered group. Apple's leaks tool reported zero leaked bytes at exit in the optimized filter probe.

The signed 879 helper inspected, reviewed, moved and restored files in a disposable application and home. The checks included a competing LaunchAgent label, changed executables, shared containers, data-only reset and byte-for-byte restoration of browser registrations and selected recent-document history. The helper exited and its test home was removed. [Packaged checks](../../dist/native/Comparisons/878-879/removal.json)

## Foreground page changes

A separate run opened the packaged app with a saved scan and a library of 128 fixture apps. After a warm-up, two round trips exercised 18 transitions through Storage, Apps, Updates, Left behind and Library. The same 1,380 × 900 window remained in front and unobscured. Each destination exposed the expected labels. The median from the accessibility action to the first captured content change was 91 ms. Returning to Library from Left behind took 180 and 182 ms. Opening Updates took 156 and 149 ms. These are still noticeable transitions and remain open for profiling.

The desktop process footprint was 41.8 MiB before navigation, 63.0 MiB after the first circuit and 63.0 MiB after the second. The helper went from 8.2 through 12.4 to 12.8 MiB. This short run does not establish the long-session trend. [Window and process observations](../../dist/native/Comparisons/878-879/apps-pages.json.gz)
