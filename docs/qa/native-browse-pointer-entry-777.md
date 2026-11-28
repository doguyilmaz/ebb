# Respond when the pointer enters a Browse map

Build **0.8.530 /776** highlights a map region on mouse movement within the native view. The AppKit tracking area also listens for pointer entry and exit. If the entry arrives without a separate movement event, the map can keep its neutral caption until the pointer moves again.

Build **0.8.531 /777** handles the entry with the same hit test and hover update used for movement. The regression delivers a single AppKit entry event to each mounted map mode. Rings, Blocks and Columns highlight the correct file and update the linked caption without rebuilding geometry.

## Foreground pointer verification

The new pointer route in the launch probe uses ScreenCaptureKit on an isolated, signed copy of each prepared app. It opens Browse and activates the Blocks and Columns controls through Accessibility. It then posts pointer movement into an exact saved folder region, clicks that region, and clicks the parent control. In Blocks it points beside the top label, where a nested child cannot intercept the action. The probe verifies the starting hover state, actual cursor location, exact folder breadcrumb, return to the saved root and foreground visibility at the endpoints.

The capture records the first changed workspace frame and the last change sampled in 650 ms. A missing hover caption is recorded as a missed response with no latency value. Folder entry timing describes visible feedback, while the exact resulting folder is checked independently after capture. The inputs are synthetic macOS pointer events. These samples cover WindowServer frames and do not constitute a physical trackpad or display-presentation benchmark.

## Paired results

Three measured launch pairs followed a warm-up pair for each fixture, with the build order alternating. The app used an uncovered 1380 × 900 window on Mac14,9, macOS 26.7.1. Each probe moved the pointer away from the chart first and confirmed the exact branch was clear. Without this starting control, initial Blocks hover sometimes worked in the earlier build. The measurement concerns the first entry from outside the map.

| Branch and saved fixture | 776 verified | 777 verified | 777 first changed frame, median (range) |
| --- | ---: | ---: | ---: |
| Blocks, 28 files | 0/3 | 3/3 | 23.1 ms (8.6–27.2) |
| Columns, 28 files | 0/3 | 3/3 | 15.9 ms (12.7–16.2) |
| Blocks, 16,800 files | 0/3 | 3/3 | 22.8 ms (10.1–24.1) |
| Columns, 16,800 files | 0/3 | 3/3 | 13.0 ms (12.2–14.8) |

Both builds completed all 48 measured folder and parent clicks on their exact targets. All 120 measured actions retained their window bounds at both endpoints. The source files and saved scans retained their fingerprints, and the owned helper exited after each launch.

| Folder-entry workload | First changed frame, 776 → 777 | Last changed frame, 776 → 777 |
| --- | ---: | ---: |
| Blocks, 28 files | 158.2 → 148.5 ms | 374.3 → 364.2 ms |
| Columns, 28 files | 96.3 → 83.7 ms | 294.6 → 298.9 ms |
| Blocks, 16,800 files | 278.8 → 298.2 ms | 494.2 → 517.0 ms |
| Columns, 16,800 files | 147.1 → 159.0 ms | 348.9 → 357.8 ms |

Wide Blocks still has a long wait before visible feedback and another change approximately 219 ms later in 777. The wide Columns parent action also had a later final change in this sample, with medians of 216.1 → 332.1 ms. Clicks follow the hover action, so 777 starts its clicks with a highlighted tile and 776 does not. This comparison establishes the hover response and surfaces the navigation delay. Attribution of the navigation wait, continuous screen presentation, resize behavior and physical input remain open.

The focused run passed 73 XCTest and 30 Swift Testing cases. Both prepared packages passed strict deep signature verification. The exact 777 helper passed all seven bound-scan, review and duplicates checks.

[Paired chart](../../dist/native/Comparisons/776-777/pointer.html) · [Raw window observations](../../dist/native/Comparisons/776-777/navigation.json) · [Verification summary](../../dist/native/Comparisons/776-777/verification.json)

Repeat the foreground route with the prepared packages and Accessibility and Screen Recording access.

```sh
python3 scripts/native-launch-benchmark.py dist/native/Prepared/0.8.530-776/ebb.app \
  --against dist/native/Prepared/0.8.531-777/ebb.app \
  --runs 3 --scenario small --scenario wide --navigation-cycles 1 --navigation-route browse-pointer
```
