# Browse Columns geometry at different window sizes

Columns previously built one chart item per positive-weight node, then discarded every lane too short to draw. Build 873 skips those branches while walking the tree. Hidden siblings still contribute to the totals, the vertical positions of later rows and their color slots. Rings also uses the simplified traversal over the original children.

## Geometry and interaction

Two release-optimized Swift probes compiled the 872 and 873 geometry implementations with the same fixtures and compiler flags. At 800 × 600 points the dense fixture has 12 folders with 19 files each, giving 240 items of which 68 are visible in Columns. Each of six alternating pairs of processes discarded two warm-up batches and timed ten batches of 1,000 geometry builds. The median of the per-process medians fell from 96.2 to 21.5 µs per build. This measures geometry in isolation. [Batch measurements](../../dist/native/Comparisons/872-873/geometry.json) · [Swift probe](../../dist/native/Comparisons/872-873/geometry-probe.swift)

Across dense and mixed fixtures, both implementations produced identical output for all 56 layouts, covering Rings and Columns, allocated and unique weights, and seven viewport heights from 48 to 960 points. The comparison included ordered item identities, angles, sibling and folder color slots, shape and label bounds, rotations, size visibility and branch roles. The serialized outputs had SHA-256 digest `8bdb05bc5a803b6eb2c943d2b2b9b29c09c6cbbda176f46eb7b6b2db1e75d082`.

The 78 focused native tests passed. They cover the new layout comparison against the full tree, hit testing, keyboard and pointer interaction, linked selection, captions, and workspace layout at its minimum size in light and dark appearances.

## Packaged navigation

Five measured launches per build followed one warm-up. Both signed packages opened copies of the same saved scan of 16,800 files. The probe activated sidebar and mode buttons through Accessibility and used pointer input on the chart. All 100 measured actions reached their intended targets with the window in front. Outer bounds matched before and after every action. Across 1,315 captured frames, 0 actions changed their reported screen or content rectangle. The source fingerprints matched after the run and every owned helper exited.

Times below run from input to the first sampled content change. Each cell shows the median and full range of the five observations.

| Action | 872 (ms) | 873 (ms) |
| --- | ---: | ---: |
| Browse | 140.8 (131.9–147.1) | 140.7 (131.8–147.6) |
| Blocks mode | 28.8 (23.2–39.3) | 28.6 (24.2–36.6) |
| Blocks hover | 27.5 (17.6–30.3) | 24.6 (21.9–34.9) |
| Blocks enter folder | 110.4 (102.9–144.9) | 98.0 (95.8–135.2) |
| Blocks parent | 79.2 (72.0–86.5) | 81.6 (67.8–99.7) |
| Columns mode | 33.0 (28.4–36.7) | 31.6 (27.9–44.3) |
| Columns hover | 23.6 (18.3–29.8) | 27.5 (24.2–32.9) |
| Columns enter folder | 75.9 (62.1–92.1) | 68.3 (67.4–78.2) |
| Columns parent | 100.3 (91.1–104.7) | 90.7 (64.8–101.7) |
| Storage | 109.5 (84.6–128.2) | 90.0 (87.0–103.8) |

The resource sample spans all ten actions. CPU is accumulated process time over the route. Footprint is the process lifetime peak through its final action.

| Process measurement | 872 | 873 |
| --- | ---: | ---: |
| desktop CPU (s) | 1.3 (1.3–1.3) | 1.2 (1.2–1.3) |
| helper CPU (ms) | 2.5 (1.2–2.9) | 0.8 (0.5–2.3) |
| desktop peak (MiB) | 53.5 (53.4–53.5) | 53.6 (53.4–54.2) |
| helper peak (MiB) | 11.4 (11.2–11.8) | 11.2 (11.2–11.9) |

The geometry saving is less than a tenth of a millisecond in the dense fixture. Five observations of an entire transition cannot attribute its latency to this change. Display scan-out, trackpad scroll pacing and whole-app leak behavior remain unverified here. [Raw navigation samples](../../dist/native/Comparisons/872-873/navigation.json.gz)
