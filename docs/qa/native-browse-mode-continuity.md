# Browse chart continuity

Build **0.8.217 /463** changes Rings, Blocks and Columns in the same AppKit view. The chart and Contents scroll viewport keep their bounds. Changing chart geometry retires the old action generation. The native layers for common paths can be reused, with their previous animation and opacity state cleared.

The mounted regression failed all six mode changes before the fix and covers two window sizes and both appearances. The chart and file/list panel still share the same exterior edges. A separate regression measured the Rings center name and amount rising by 11 points when hover appeared. Both now stay in their place as the share annotation appears and disappears.

Highlighting uses the visible hierarchy prepared when chart geometry is built. Each change only writes the layer opacities that differ. The regression compares the full set of highlighted regions against the displayed ancestor and descendant paths for all three charts, including neighboring folders with the same name prefix. The existing linked test checks stable cursor feedback, zero hover-driven geometry rebuilds and no publication for repeated input at the same item.

## Component measurements

Synchronous AppKit work in Debug on the same Mac. The direct case samples 600 highlight updates per mode. The linked case exercises 1,000 row exits and entries with twelve registered Contents rows and 240, 220 and 68 rendered regions. The before and after runs used the same fixture and measurement code.

| Chart | Direct median, µs | Direct p95, µs | Linked row median, µs | Linked row p95, µs |
| --- | ---: | ---: | ---: | ---: |
| Rings | 232.7 → 51.2 | 304.6 → 69.7 | 442.0 → 261.9 | 498.8 → 307.4 |
| Blocks | 177.0 → 8.7 | 248.8 → 13.8 | 326.0 → 154.1 | 380.0 → 170.0 |
| Columns | 59.5 → 8.7 | 71.8 → 12.4 | 135.4 → 86.8 | 151.4 → 96.5 |

Each linked run reached the same highlighted-region checksum as the baseline. The timing excludes pointer delivery, hit testing, display presentation and physical frame intervals.

## Live and packaged verification

The first QA copy opened the regular Storage view instead of the intended fixture. It was quit before navigation. The successful run used the production Swift sources in a dedicated Debug app with a startup entry point that sets the private home and port before the app initializes. Its helper came from the signed 463 comparison bundle. The window and the helper’s status both verified the isolated SampleDisk scan before interaction.

The recorded macOS flow passed twice with 29 checks and actions per replay. It opens Browse, switches to Blocks, enters Design Studio through Contents, switches to Columns there, expands the map, returns to SampleDisk in the expanded pane, restores the layout and switches back to Rings. The saved scan ID and all 96 file hashes match after both runs. Focused validation passed 70 XCTest and 29 Swift Testing cases. The full suite passed 850 XCTest and 267 Swift Testing cases, with seven opt-in skips. Prepared builds 462 and 463 passed strict signature verification.

After both owned apps and their test helper exited, the inactive builds, renders and fixtures released 1.46 GiB. The prepared comparison archive remains available.

## Keep the Contents position and open the intended folder

Build **0.8.229 /475** gives the Contents pane a saved position for each folder. A new folder starts at the top. Going back or restoring the standard workspace from the expanded chart restores the saved position. The native scroll view stays mounted during folder navigation. The list keeps up to 24 positions and clears them when the scan root changes.

| Before | After | What this helps the user do |
| --- | --- | --- |
| A new folder inherited the old scroll offset | Each folder opens at the top or at its own saved position | Find the first entries and return to the same place in the parent |
| Only Rings had an in-chart parent affordance | The shared chart footer provides Parent, including in the expanded layout | Return one level from Rings, Blocks or Columns |
| The accessible region frame appeared vertically reflected | AppKit receives a converted frame for the flipped chart | Reach the same folder from its chart shape and accessibility label |
| Dense Columns hid names while visible Blocks and Columns summaries shared a gray fill | Fitting short rows get compact labels. Nested summaries use a softened branch color | Follow the same branch across labels, depth and the Contents pane |

[Blocks before summary coloring](native-browse-blocks-before-475.png) · [Blocks after](native-browse-blocks-475.png) · [Columns with dense labels](native-browse-columns-475.png)

The mounted regression reproduced a first visit to a child at 370 points and a return to its parent at the child's 185-point offset. The verified build opens the child at zero, returns the parent to 370 and returns the child to 185, including after its Contents pane unmounts. Chart actions also check the displayed folder and scan revision. A response carrying a different path stays out of the folder cache and cannot replace the visible chart.

The first foreground candidate opened Draft 19 when the test tapped the accessibility frame reported for Client Work. A flipped-view probe measured a 246-point difference between the painted and reported positions. The corrected frames match the painted regions for Rings, Blocks and Columns before and after moving the AppKit window. [Apple AppKit accessibility frame documentation](https://developer.apple.com/documentation/appkit/nsaccessibilityelement-swift.class/accessibilityframeinparentspace)

| Foreground check | Evidence |
| --- | --- |
| Open Design Studio from the Blocks Contents pane | Child contents and Parent for SampleDisk appear |
| Switch to Columns and select Client Work on the chart | The exact Client Work breadcrumb appears |
| Expand and return through both parents | Design Studio and then SampleDisk appear, and Parent disappears at the scan root |
| Restore layout with Escape and switch to Rings | The original Contents pane and root entries return |

Two consecutive 40-step Argent replays passed on an isolated Debug UI using the exact helper from the signed package. The saved scan ID and all 46 fixture file hashes matched afterward. The previous prepared app also retained its executable and metadata hashes. Data for the position test came from a mounted AppKit viewport with long folder listings, while the foreground replay exercised the pointer and keyboard route.

Two thousand warm hit queries per mode kept the same checksum and made no geometry rebuilds. The observed p95 values were 71.0 µs for Rings, 63.9 µs for Blocks and 20.5 µs for Columns. These are component measurements. VoiceOver speech and physical frame pacing remain open.

The final suite passed 870 XCTest cases and 277 Swift Testing cases, with seven opt-in skips. The exact packaged helper passed the native integration smoke, including scans, scoped plan approval, Trash and restore in an isolated home. Both comparison applications passed strict signature verification.
