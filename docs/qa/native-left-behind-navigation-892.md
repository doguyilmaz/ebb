# Watching for leftover files

Apps → Left behind now explains when ebb can notice an app disappearing from a watched folder and how to review the files it leaves behind. The two launch choices sit together. At larger widths, an example shows why an app cache can be reviewed while shared data stays in place. [Earlier welcome](../../dist/native/Comparisons/891-892/891-watch-light.png) and [revised welcome](../../dist/native/Comparisons/891-892/892-watch-light.png).

Searching the list can hide the app whose report is still open. **Show open app** clears the search and brings its row back into view. It keeps the open file inspection and draft selection. [Filtered file review](../../dist/native/Comparisons/891-892/892-search-dark.png).

The Apps pane now requests a catalogue load only on its Library tab. Section changes still go through the workspace loader, and switching tabs still cancels the previous page request. Left behind keeps its own observation and selected-app inspection.

## Verification

The mounted native search test entered an app name and then a query with zero matches. In both appearances it pressed the button at its rendered label and verified the cleared search field, the restored table selection, the same file outline, the same inspection ID and the previously selected file. The opt-in test also checked that both actions fit on the same baseline at 569 pt and that the example and heading fit side by side at a 900 pt workspace width. [Narrow dark welcome](../../dist/native/Comparisons/891-892/892-watch-narrow-dark.png).

The focused run passed 44 XCTest cases and two Swift Testing cases. The separate integration run passed the remaining XCTest case with the signed package’s helper. It exercised FSEvents detection, inspection with an initially empty selection, data-only Trash and Undo, and stopping the watch in a temporary home. [Helper evidence](../../dist/native/Comparisons/891-892/watch-trash-undo.json).

## Foreground navigation

The paired release probe alternated isolated copies of the two signed apps with the same 128 application fixtures. Each build had one warm-up and three measured launches with two nine-click circuits per launch. All 108 measured clicks reached the requested destination, kept the window bounds stable and preserved the saved sources. The helper exited after every run. [Frame and resource observations](../../dist/native/Comparisons/891-892/navigation.json.gz).

Times below are medians from input to the first frame in which at least 1% of sampled workspace pixels changed by more than 24 color-channel levels. Each destination had six observations per build.

| Transition | 891 (ms) | 892 (ms) |
| --- | ---: | ---: |
| Storage → Apps library | 168 | 172 |
| Library → Updates | 92 | 102 |
| Updates → Left behind | 28 | 41 |
| Storage → Left behind | 44 | 47 |
| Left behind → Library | 113 | 117 |

Build 891 returned from Storage to Left behind in 38–59 ms. Median desktop CPU time over two circuits was 3.44 s. Median peak sampled resident memory was 148.7 MiB.

Build 892 returned from Storage to Left behind in 40–72 ms. Median desktop CPU time over two circuits was 3.55 s. Median peak sampled resident memory was 147.8 MiB.

These observations cover the watch opt-in screen. Navigation with a populated list of removed apps and long-session frame pacing remain open.
