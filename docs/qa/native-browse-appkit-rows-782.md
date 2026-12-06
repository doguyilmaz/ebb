# Use AppKit controls for the visible Browse Contents rows

Build 781 reduced first-frame latency in a wide folder and increased desktop CPU along the ten-action Browse route. It also added 20–23 ms to the sampled small-folder return. A new one-second main-thread sample used the prepared 781 app on the 28-file fixture. In three of four parent returns, the dominant Contents coordinator branch appeared in 36–43 samples. Within it, layout of the SwiftUI row hosts appeared in 27–33 samples. The fourth sample did not catch that coordinator branch. The requested sampling interval was 1 ms.

Build **0.8.536 /782** keeps the AppKit viewport and uses native buttons, labels and checkbox controls inside its reusable rows. The chart link still receives pointer and keyboard focus from the exact row. The row action checks the current folder, reading and entry before opening or changing the cleanup draft. Reusing or disabling a cell releases the old control focus. Closing file details restores focus only while the same button still represents the same item.

The mounted checks cover folder and sort scroll restoration, filtering and the empty state, linked hover across map modes, both appearances and retained chart geometry. The native row regression focuses an exact file, checks and clears its selection, opens its file detail and verifies that the old controls cannot act after the display changes folders. A long Turkish filename in a minimum-width window exercises both title lines. Text that exceeds the two-line limit uses the native trailing ellipsis. The full name remains the button's accessible label and the full path remains its tooltip.

## Live controls and first destination frame

The ad-hoc signed builds ran against the same 16,800-file recorded scan on Mac14,9, macOS 26.7.1. A probe read the visible **Select Sample 2399** checkbox's exact window coordinates and control value. It posted a mouse click to that point, read the checked value, cleared it through Accessibility and read the value again. All four runs completed the exact route and passed those checks. The generated scan and source fingerprints matched and the helper exited after every launch. Both bundle signatures and the seven bound helper checks passed. The focused native run passed 123 XCTest and 41 Swift Testing cases.

The 920 × 600 WindowServer stream captured the map, Contents and toolbar bands. The first map frame had at least 10,000 map pixels with a channel delta above 24. The measured pair arrived at 127.2 and 113.6 ms from the synthetic click, and the warm-up pair at 131.4 and 101.2 ms. The Contents band changed on the same frame in each launch. It had no subsequent changes above that threshold during the captured window. Both appearances were also inspected in mounted renders.

[First-frame and appearance comparison](../../dist/native/Comparisons/781-782/contents.html) · [Pixel deltas](../../dist/native/Comparisons/781-782/frame-deltas.json) · [Control replay](../../dist/native/Comparisons/781-782/live-actions.json) · [Helper checks](../../dist/native/Comparisons/781-782/helper-checks.txt)

## Standard navigation and resources

The standard probe alternated the final 781 and 782 bundles for three measured pairs per fixture after warm-up. All 120 actions verified the exact destination, foreground visibility and unchanged window bounds at the endpoints. The recorded input and saved scan fingerprints matched. The owned helper exited after each launch.

| Route | First changed frame, 28 files (781 → 782) | First changed frame, 16,800 files (781 → 782) |
| --- | ---: | ---: |
| Enter a Blocks folder | 128.2 → 90.5 ms | 144.0 → 108.3 ms |
| Return to the parent in Blocks | 111.4 → 62.3 ms | 97.0 → 92.9 ms |
| Enter a Columns folder | 80.4 → 66.7 ms | 119.9 → 93.4 ms |
| Return to the parent in Columns | 97.7 → 59.5 ms | 96.5 → 80.4 ms |

All measured small parent returns are faster in 782. The wide Blocks parent ranges overlap. These are times to the first changed sample from synthetic input. The instrumented replay above independently checks the destination map and Contents frame.

| Fixture | Desktop CPU | Helper CPU | Desktop lifetime peak | Helper lifetime peak |
| --- | ---: | ---: | ---: | ---: |
| 28 files | 1353.5 → 1037.7 ms | 2.19 → 1.83 ms | 57.45 → 54.06 MiB | 8.24 → 8.28 MiB |
| 16,800 files | 1558.1 → 1350.5 ms | 3.94 → 4.52 ms | 62.14 → 57.03 MiB | 11.88 → 11.66 MiB |

CPU medians are accumulated process time over the ten-action route. Peak footprint covers each process from launch through the end of the route. The three desktop CPU ranges do not overlap between builds on either fixture. The helper CPU and footprint ranges overlap. The observed first-window medians went from 284.9 to 302.2 ms on the small fixture and 286.1 to 300.5 ms on the wide fixture. Startup attribution, sustained or repeated-use resources, physical display timing and VoiceOver reading order remain open.

[Raw standard measurements](../../dist/native/Comparisons/781-782/navigation.json) · [Baseline stack-sampling runs](../../dist/native/Comparisons/781-782/baseline-sample.json)
