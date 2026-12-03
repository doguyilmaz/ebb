# Finding a particular installation in Apps

The Library search in build 0.8.656 (902) accepts an absolute app or folder path. A query beginning with a slash matches from the start of the recorded location. Searching for `/Applications/Studio.app` therefore excludes the copy at `/Volumes/Work/Applications/Studio.app`. A relative fragment such as `Work/Applications` can match within a path. Both the live catalogue and disk-scan inventory use this filter. Filtering keeps the app already open for review.

If a saved query returns no rows on entry and no app is open, the detail pane offers **Clear search**. Clearing it restores the list and the ordinary selection. When a live search yields zero rows, the export menu can still offer the last disk-scan inventory if one exists. Export choices for the filtered live rows stay disabled.

In the icon grid, each tile retains its visible-rect tracking area across layout changes. AppKit tracks the visible rectangle as the view moves or resizes.

## Verification

The Release test run passed 19 XCTest and 12 Swift Testing cases. With 1,000 entries and 200 status updates, the mounted grid contained six tiles and retained the same item, icon source and scroll position. The path-search regression covered both complete paths, a case-varied external folder and a relative folder fragment. The saved-query test rendered the empty library and verified that clearing the search restored the app.

Mounted views were rendered at the 1112 × 704 workspace size. In the light list, filtering to Media Studio kept Archive Studio open and displayed the search recovery action in the footer. In the dark grid, two Archive Studio installations had distinct filenames and only the selected tile was highlighted. [Light filtered list](../../dist/native/Comparisons/901-902/app-library-search-light.png) and [dark icon grid](../../dist/native/Comparisons/901-902/app-grid-copies-dark.png).

The Mac reported its display asleep. These checks cover layout, selection and reuse. Visible frame pacing during physical input remains open.
