# Read the name of a thin Browse tile

Build **0.8.596 / 842** shows a compact name and size beside the focused tile in Blocks and Columns when the tile cannot fit its own text. The swatch uses the tile’s current chart color. The readout stays inside the plot and leaves the focused tile unobstructed. The chart’s existing caption continues to show the location and share.

| Before | After | Why |
| --- | --- | --- |
| A thin tile shows only its focus outline. Its name is in the chart footer. | The name and size appear beside the focused region. | The reader can keep looking at the same part of the chart. |
| Row and tile geometry is proportional to size. | Hover and keyboard focus reuse a small native view beside the region. | Small entries stay identifiable while all chart and hit-test geometry stays proportional. |

AppKit tests mount dense Blocks and Columns views, verify exact name and size, test both plot edges, and keep the overlay from taking pointer hits. Stationary focus preserves the frame and reuses the same view. The 38 XCTest and 18 Swift Testing cases cover this regression, linked caption and Contents focus, safe action routing, and geometry reuse. The existing component benchmark completed 2,000 native hit queries per mode with zero builds of new geometry. Those timings measure lookup only, independently of pointer delivery and display presentation.

The signed bundle opened the saved 36-folder fixture in Columns and passed all seven packaged-helper checks. The foreground harness did not deliver a repeatable pointer focus to the chart. The images below capture the mounted AppKit renderer with the same focus and the new readout hidden or visible. Foreground hover, physical trackpad pacing, and spoken VoiceOver remain separate checks.

[Mounted comparison](../../dist/native/Comparisons/841-842/comparison.html) · [Component measurements](../../dist/native/Comparisons/841-842/component-measurements.json) · [Packaged-helper checks](../../dist/native/Comparisons/841-842/helper.txt)
