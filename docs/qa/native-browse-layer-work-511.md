# Reduce layer work during Browse navigation

Build **0.8.265 /511** creates a chart text layer when its label first fits. A reused label can be hidden and shown again as the view changes. New regions and nonanimated updates use the enclosing layer transaction. Reused regions still animate from their current presentation when pointer navigation calls for a morph. Hit testing and accessibility share the path bounds already computed for each region.

## Measurement

The existing offscreen AppKit test used a fixed 800 × 600 point view and the same dense fixture with up to 240 visible regions. Each run warmed 20 folder round trips and measured 30 more. Each round trip opened the same child and returned to its parent. The table gives the median of three runs’ medians and p95s for each version, in milliseconds.

| Mode | Before median | After median | Before p95 | After p95 |
| --- | ---: | ---: | ---: | ---: |
| Rings | 9.64 | 8.86 | 10.97 | 9.87 |
| Blocks | 9.50 | 8.39 | 10.04 | 9.14 |
| Columns | 3.69 | 3.29 | 4.03 | 3.52 |

Rings varied between runs. Its individual medians were 10.08, 9.64 and 9.35 ms before, and 8.86, 8.48 and 11.45 ms after. The test measures synchronous geometry, layer, label and accessibility setup in a debug build. Foreground input latency and compositor frame pacing remain separate measurements.

## Verification

The focused native checks verify text allocation, displayed label contrast and bounds, path matching during morphs, accessibility frames, keyboard navigation, hover handoff, and Reduce Motion cancellation. A freshly opened dense Rings map has name layers only where a name fits and zero size-text layers.

The signed 511 app used an isolated scan of 12 folders and 228 individually stored files. It opened Workspace-12 and returned to DenseMap in Rings, Blocks and Columns while retaining a different folder’s cleanup selection. The expanded chart opened the exact Project-19.bin location. Command-Up returned to the parent and Escape restored the companion list with the selection intact. A separate small-file pass checked that the chart offered its summary. The authored dense files, saved metadata and tree retained their fingerprints and the journey recorded no cleanup.

The full Swift run counted 932 XCTest cases with seven opt-in skips and passed 291 Swift Testing cases. The native integration sweep passed against the packaged helper. The app and its isolated clone passed signature checks and their executable payloads matched after normalizing the local signature allocation. Build 510’s metadata and executable fingerprints were preserved.

## Remaining Columns layout issue

The same dense saved scan showed 12 folder regions and zero second-depth file regions in foreground builds 510 and 511 at the default window size. Both drew the folder regions in the left half of the map and left the right half empty. Columns takes its width from the maximum depth before dropping regions below the drawing threshold. The folder and all 19 files remained reachable by opening the branch. This checkpoint leaves the empty-column layout open.
