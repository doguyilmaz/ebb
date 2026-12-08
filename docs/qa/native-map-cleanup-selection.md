# Cleanup selection from Storage and Browse maps

Prepared **0.8.173 /419** from `c11ca5f`.

Build 418 always showed Add to cleanup in a map’s context menu. With the menu open, an intervening selection change made Add remove an already selected file. An already selected file still produced the Add label. Native AppKit menu invocations reproduced both cases in Rings, Blocks and Columns.

All map entry points now read and update the workspace cleanup selection. The menu shows Add or Remove based on selection when it opens and executes that specific operation when pressed. Its existing map-generation check still retires commands after navigation, suspension or detach. With keyboard focus on the map, arrow keys highlight a location and Space toggles its selection. Key repeats, Command, Control and Option shortcuts, and synthetic summary regions preserve the existing selection.

Mounted tests exercise the normal and expanded Storage maps and every Browse chart mode. They add an exact path through the native menu and remove it with Space. Both operations keep the geometry build count unchanged. The focused run passed 46 tests. In the dense synthetic map check, highlight p95 was 0.326 ms for Rings, 0.199 ms for Blocks and 0.069 ms for Columns. Physical pointer and frame-time measurements remain open.

The full Swift run passed 1,056 tests with seven opt-in skips. Four Go cleanup approval and authorization tests passed. Strict app signature verification passed, and all 725 recorded file hashes across the 145 earlier packages matched. Removing the idle owned scratch released 1,398,083,584 allocated bytes.
