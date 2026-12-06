# Returning to a match after the copy finder closes

In 0.8.691 (937), a change to the selected match dismisses its copy finder. Returning to the earlier match leaves its files available for inspection. Starting a results update also dismisses the finder. A callback retained from the closed finder cannot select a copy. The review draft still belongs to the original match.

The regression fixture starts with the finder open in a native window. It changes from a six-copy match to a two-copy match, whose toolbar has no finder, then returns. With the build 936 workspace, the panel was visible, hidden and visible again. With build 937 it was visible, hidden and stayed hidden. The replay covers light and dark appearances. The mounted test also delivers a selection from the retired list and verifies the comparison and file review draft. The console was locked during this run. Physical mouse delivery and display frame timing remain open.

[Compare both windows](../../dist/native/Comparisons/936-937/finder.html)

Forty focused comparison and finder tests passed. An isolated launch of the signed candidate loaded the saved workspace and folder map, retained the fixture fingerprints and exited with its helper. [Packaged launch](../../dist/native/Comparisons/936-937/launch.json).

The closed finder no longer contributes its button bounds. A trial using a named coordinate space and a second piece of view state showed essentially identical large-match selection times and was discarded. The shipped change keeps SwiftUI’s anchor placement and supplies it only while the finder is open.

For a regression check, the same [8,192-copy driver](../../dist/native/Comparisons/935-936/probe.swift) alternated five separate processes per version using debug SwiftPM objects. The median of process medians for returning to the large match was 46.58 ms before and 44.24 ms after. The ranges overlap. Returning to the small match measured 33.12 and 30.95 ms respectively. Median peak RSS was 87.5 and 87.4 MiB. Both versions created six copy items initially and twelve after scrolling to the end. These observations cover synchronous native layout. The optimized build 936 timings belong to a separate run. [Individual observations](../../dist/native/Comparisons/936-937/navigation.json).
