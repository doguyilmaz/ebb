# Apps tab layout

Apps gives Library, Updates and Left behind the content area available below its header. Previously the stacked pages participated in sizing the container together, including the retained Library behind another tab. Build 890 sizes the content area from the window first, then lays out each page in that area. Library still creates its native browser on first use and retains the list and icon reading positions across tab changes.

The preceding build fixed a separate problem with the selected file check getting stuck during rapid navigation. [File check and baseline verification](native-app-library-handoff-889.md).

## Verification

At 900 and 1,112 pt content widths the library scroll view fits inside the window. Leaving the tab disables its retained table, and returning restores the same table, viewport bounds and selected app. The 2,048-entry fixture also verifies the reading position for both list and icon layouts. The Updates suite checks its native list geometry across loading, failure, operation and result states in light and dark appearances. The owned-helper test separately exercised a watched app disappearing, a data-only review, Trash and Undo. [Packaged helper verification](../../dist/native/Comparisons/889-890/absent-store.json).

## Pointer timing

The first pair used the same packaged 889 helper for both executables to isolate the UI change. The second pair used the final signed 890 package and reversed the launch order. Both 890 desktop executables have Mach-O UUID 9E79281E-59AF-35DE-BAEE-017EC5B5C70B. Across the pairs, 144 measured foreground pointer clicks reached the expected destinations with stable window bounds. The 128 application fixtures and two saved scans retained their fingerprints, and every helper exited. [Controlled comparison](../../dist/native/Comparisons/889-890/overlay.json.gz) and [signed package comparison](../../dist/native/Comparisons/889-890/production.json.gz).

| Destination | 889 | 890 |
| --- | ---: | ---: |
| Apps | 192 ms | 168 ms |
| Library from Left behind | 158 ms | 103 ms |
| Updates from Library | 151 ms | 89 ms |
| Left behind from Updates | 45 ms | 48 ms |
| Return to Left behind from Storage | 61 ms | 70 ms |

Times are pooled medians of eight clicks per destination on an M2 Pro. A change counts when at least 1% of sampled workspace pixels change by more than 24 color-channel levels relative to the previous sampled frame. The pointer is excluded. Using only the final package comparison, Library was 168 versus 103 ms and Updates was 151 versus 99 ms.

Desktop process CPU time per two navigation circuits was 4.27 s on 889 and 3.88 s on 890. The median of the highest sampled desktop RSS across four measured runs per build was 145.7 and 143.5 MiB. Helper CPU was 0.715 and 0.714 s, with sampled RSS of 28.5 and 28.1 MiB. Returning to Left behind was slower in both comparisons and remains open. Longer sessions and real user libraries need separate measurements.

The narrow verification layout keeps the package name, result status and Verify result action visible. Its secondary status sentence truncates at 900 pt and has a full-text help label. The wide managed layout keeps the version comparison and footer actions visible while its file locations scroll. [Narrow light fixture](../../dist/native/Comparisons/889-890/verification-light.png) and [wide dark fixture](../../dist/native/Comparisons/889-890/managed-dark.png).
