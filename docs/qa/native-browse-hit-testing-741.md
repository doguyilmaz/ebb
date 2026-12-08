# Browse map pointer lookup

Build **0.8.495 /741** groups stationary chart shapes by vertical band when a map has at least 32 regions. The exact shape decides the hit and the frontmost region retains precedence. Geometry changes rebuild the bands. During a folder animation the hit search still uses the presented paths.

## Component measurements

Both debug builds used the same dense fixture and 800 × 600 point view on the same Mac. Each mode ran 2,000 hit queries. The result checksums matched and neither build rebuilt geometry during the queries.

| Mode | Regions | Build 740 median / p95 | Build 741 median / p95 |
| --- | ---: | ---: | ---: |
| Rings | 240 | 51.17 / 59.67 µs | 4.46 / 12.92 µs |
| Blocks | 220 | 23.46 / 53.25 µs | 3.29 / 6.13 µs |
| Columns | 68 | 15.04 / 19.04 µs | 1.88 / 2.38 µs |

The synchronous child-and-parent round-trip medians stayed within 2% of their earlier values. The p95 for that operation varied across the runs and was higher in the second run. This measurement covers the lookup on the main thread. Displayed frame pacing, physical pointer delivery and sustained desktop CPU and memory need their own measurements. [Raw samples](../../dist/native/Comparisons/740-741/component-timing.json).

## Verification

The final focused run passed 17 XCTest cases and 16 Swift Testing cases. The dense reference test compared 4,620 points across the three modes at two view sizes, including the band edges and points outside the canvas. Existing hover, layer overlap, pointer navigation, keyboard navigation and presented-path tests passed.

The prepared app passed strict local signature verification. Its bundled helper passed all six owned-fixture checks for bound scans and rescan, location identity, retained results and duplicate search.

Use the catalog for Finder shortcuts to both packages. In Browse, open the same dense folder in each build and try Rings, Blocks and Columns. Move between adjacent shapes and gaps, resize the window, enter a child folder and use **Up** to return. Use the same scan and window dimensions for both runs. [Comparison catalog](<../../dist/Compare Apps/Compare.html>).
