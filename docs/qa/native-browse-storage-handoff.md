# First Browse entry with a ready Storage map

Prepared **0.8.178 /424** from `4d128f5`, with fixture correction `0eb9bb6`.

The same-window regression loaded Storage for `/SampleDisk` and held the more detailed Browse tree request. At build 423 the first Browse frame had no AppKit map, and the map was still missing while the request was held. Releasing the request mounted a new map inside the unchanged panel. The earlier first-entry layout check covers the separate case in which no Storage map is ready.

Browse now uses the ready Storage map of the current saved root while fetching its own detail. The Storage result stays out of the detailed folder cache. When the distinctly different detail arrives, it updates the existing native map in the same bounds. The regression also compares the panel top, bottom and workspace status divider. The chart, Contents and enlarged chart use the exact displayed folder path for labels and interactions.

A direct entry into another folder cannot present the saved root as that folder. Opening a child from the visible Storage map keeps the displayed root until the child responds. The failed-child test confirms that the root stays visible with the failure attached to the requested child. Invalidating the saved results removes the handoff even if the previous Storage map is still in memory.

## Validation

The 51 focused Browse, map input and navigation tests passed. The first wider run exposed an expanded-breadcrumb fixture with a child path and a root tree response. The corrected fixture gives the child response the same path as its breadcrumb and verifies the exact chart base. Both expanded-map tests passed, including painted control and map-frame comparisons in light and dark at 888 and 1,068 points. The final full Swift suite passed 1,062 tests with seven opt-in skips.

The packaged helper reopened a saved scan of 96 owned files. Both root maps returned the exact saved location and 12 folders. List returned eight files in its requested child and Large files returned three. The saved scan stayed the same and all 96 hashes matched. One fixture run measured 0.88 ms for the Storage map, 0.65 ms for the Browse map, 3.52 ms for List and 0.98 ms for Large files. These are helper endpoint timings. Foreground pointer and physical frame pacing remain open.

The first build hit disk exhaustion. The retry omitted debug symbols and the index store. Once the tests finished, the idle debug build was removed before release packaging ended. The remaining scratch and helper fixtures were removed after validation. The two measured removals released 1,095,462,912 allocated bytes. All 750 checked hashes across 150 earlier comparison bundles matched, and build 424 passed strict signature and version checks.
