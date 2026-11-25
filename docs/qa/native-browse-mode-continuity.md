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
